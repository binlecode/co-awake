# ADLC — co-awake 开发生命周期

本仓唯一生命周期入口：谁拍板、什么要审、跑哪档门禁、何时算交付。全局规则（`~/.agents/AGENTS.md`）已有的规则不在此重复；敲代码时的红线在 [`AGENTS.md`](AGENTS.md)；机制与原理在 `docs/ARCHITECTURE.md`。

## 1. 触发与拍板权责

**Master 拍板（只有这些停下来等人）：**

| 拍板点 | 拍什么 |
|---|---|
| 单向门 PLAN | `docs/PLAN-<topic>.md` 批准，锁定其 SHA 后才写代码。单向门 = CLI 动词/旗标/输出 Schema（`CHANGELOG.md` 顶部 Public API）、`state.json` Schema、5% 电量底线与电量释放语义、遥测无特权边界、对外发布面（cover 页、安装器协议） |
| 流程变更 | 改 `ADLC.md`、`.githooks/`、`.github/workflows/ci.yml`，或 `tests/qa.sh` 的**门禁骨架**（档位选择器、`section`/`skip`/PASS·FAIL·NOTE 计数与判定、退出码、清理与宿主态哨兵、§6 的进程安全规则）：固定变更集经独立审校（按**改前**规则 `git show <base>:ADLC.md`）后由 Master 批。新增或修改测试用例本身是普通变更，按下文独立审校即可 |
| 对外 / 破坏性动作 | `git push`；`publish-cover` 线上部署；本机 `install.sh --login` 常驻升级 |
| 审校僵局 | 第 2 轮审校后仍 `BLOCKED` |

**`tests/qa.sh --launcher` 只信号它自己启动的 PID。** 已有任何 `CoAwake` 常驻实例（登录项或手启）时，§6 输出 `NOTE` 并什么都不跑；Agent 可以执行它，但不得为让它跑起来而停掉常驻实例。需要在本机常驻实例停掉后取证时，由 Master 停实例、跑完再恢复（`launchctl kickstart gui/$(id -u)/com.binle.coawake`），把日志交给 Agent。

**PLAN 准入：** 仅当改动是单向门**且**有多种可行设计时写 `docs/PLAN-<topic>.md`（无 critic 轮，Master 直接批）。机械改动、局部修复、实现细节直接进变更集。完工同一变更集里：裁决吸收入 `docs/ARCHITECTURE.md`（现行态 + why + 重开条件），`git rm` PLAN，销 `docs/ROADMAP.md` 对应 `R<n>` 行。

**独立审校范围：** 触及 `CoAwake.swift`、`awake`、`install.sh`、`uninstall.sh`、`scripts/`、`tests/`、`gifs/presets.json`、`ADLC.md`、`.githooks/`、`.github/`、`.agents/skills/` 的变更集必须审。只改其余文档（`README.md`、`docs/`、`CHANGELOG.md`）免审；流程文件（`ADLC.md`、钩子、门禁）永不豁免。

## 2. 固定对象与工作方式

**单人仓，worktree 按需。** 小改可直接在主工作区 `main` 上做；有并发会话或需要审校隔离时，开旁置 `../co-awake-wt-<slug>`，以 `git merge --ff-only` 落回 `main`（历史保持线性），会话结束前落地或移交后 `git worktree remove`。移交写 `docs/HANDOFF-<topic>.md`（不写 `tmp/`，也不写进对方 worktree），随正常交付落到 `main`；任一线程、任一 Agent 处理完它，就在同一变更集里 `git rm`。**`tests/qa.sh` 全局只能一份在跑（任何档位）**：各 worktree 都编出同名 `tmp/awake-check`，§2 的 forward-only 用例与 §3 的启动都会把另一份运行的检查版当成常驻实例，两份并跑互相串数、假红或假绿。开跑前先确认 `pgrep -fl 'tests/qa.sh'` 与 `pgrep -fl 'awake-check( |$)'` 都为空（机器约束见 `docs/ROADMAP.md` R39）。

每一步作用在钉死的 SHA 上，不在漂移的分支名上：

| 对象 | 记法 | 用途 |
|---|---|---|
| baseline | `<base>` = 起工时 `main` SHA | diff 起点；流程变更的适用规则版本 |
| approved PLAN | `docs/PLAN-<topic>.md@<plan-sha>` \| none | 实现对照；末提交会删 PLAN，按 SHA 读 |
| candidate | `<base>..<tip>` | 审校与门禁对象；审后新增提交即新 candidate |
| 适用规则 | `git show <rules-rev>:ADLC.md` | 常规 = `<tip>`；改流程本身 = `<base>` |
| 交付 | `<land-sha>`（+ 发版时 `vX.Y.Z`） | §5 交付判定对象 |

**干净上下文审校启动模板**（子代理、新会话或外部 CLI，默认旗舰模型；只给这些，不给实现者说明、关注点或测试结果）：

```text
你是 co-awake 的独立审校者，上下文干净。只读：全局规则、本仓 AGENTS.md、git show <rules-rev>:ADLC.md，
审校对象 git diff <base>..<tip>（已批 PLAN：git show <plan-sha>:docs/PLAN-<topic>.md | none）。
按 ADLC.md §3 清单逐项查；按 §4 只跑一条门禁命令：适用的最高档（--launcher ⊃ 全量 ⊃ --core，高档已含低档，不重跑低档；
本机有常驻 CoAwake 时 §6 只会 NOTE，改跑全量并把 §6 记为未取证）。先确认无他人在跑；不写 worktree 外任何文件。
发现按危害排序：位置 · 反例 · 后果 · slug；结论只写 READY 或 BLOCKED。
```

**一条门禁命令**：实现者与审校者各自在 `<tip>` 的干净检出上只跑适用的最高档一次（档位包含关系如模板），不叠跑低档；审校者不读实现者的门禁日志。

至多 2 轮。第 1 轮 READY 所附的非阻断发现，若修复只触及非流程文件，修复提交不另开一轮，并入下一个变更集的审校，且该变更集审完前不落 `main`（发版前最后一笔则单独送审）；修复触及流程文件（§1 流程变更所列）时按新 candidate 另审。只有 BLOCKED 才开第 2 轮，第 2 轮只审上轮之后新增的提交。修复提交说明尾标 `(review <slug>)`。

## 3. 契约与测试预言机

- **证明手段只有真实二进制：** `tests/qa.sh` 驱动真编译的 `tmp/awake-check`，断言可观测副作用（JSON 输出、`state.json`、进程表、`caffeinate` 子进程、`LOG_*` 行）。允许的钩子与禁区见 `AGENTS.md` 红线 4。
- **行为变更带红：** 新/改用例在 `<base>` 上（或定点改坏被守护的那行，改坏代码永不提交）跑出红日志，与 `<tip>` 的绿日志一并存 `tmp/`。拒绝路径（如 ≤5% 释放、launch-only 旗标被拒）须证明被禁动作没发生、应保状态仍在。
- **`NOTE` 是未答问题，不是 PASS：** 本次改动涉及的用例出 `NOTE` 即阻断发布，换能观测的机器或由人补验并记录。
- **人工菜单走查**是边界不是缺口（原理见 `docs/ARCHITECTURE.md` §13）：改到 `NSMenu` 排布/文案时由人用 `osascript tests/menu-dump.applescript <pid>`（独立 `CO_AWAKE_STATE_FILE`）前后 diff 验收；agent 不得代填 PASS。
- **文档只写现行态**：settled 问题一条 = 现行裁决 · why · 重开条件；变更史只进 `CHANGELOG.md` 与 git。

**审校清单（按危害排序）：** 通用七项 `silent-failure`（回退成看似合理的结果、吞错、判一份交另一份）· `doc-drift`（本次改动使之失真的文档、`AGENTS.md`、技能同变更集修正）· `contract`（与已批 PLAN 及 Public API 一致）· `scope`（每个文件服务目的；`VERSION`/`CHANGELOG.md` 只在发版变更集里动）· `test-rigor`（确切值断言、旧码红日志）· `simplicity`（更简单、优先删除的做法）· `dead-code`（本次留下的孤儿）。本仓必查：`AGENTS.md` 红线 1–10 逐条；无残留 `caffeinate -w <pid>` 泄漏（下列命令）；脚本在 `/bin/bash` 3.2 下可跑。

```bash
pgrep -fl caffeinate 2>/dev/null | sed -n 's/.*-w \([0-9][0-9]*\).*/\1/p' | while read -r pid; do
  ps -p "$pid" >/dev/null 2>&1 || echo "  LEAK: caffeinate -w $pid"; done
```

## 4. 门禁与证据准入

整份输出先存 `tmp/<gate>.log` 再读；日志首行或文件名带被测 SHA。QA 证据只在干净检出上产出：`git status --porcelain` 为空且 `HEAD` 就是被测的 `<tip>` / `<land-sha>`；脏工作树上跑出的日志不算任何 SHA 的证据。

| 门禁 | 何时 | 判定对象 | 红/绿证据 |
|---|---|---|---|
| `tests/qa.sh --core` | 每个变更集；发版提交上再跑一次 | 工作树编出的真二进制：零警告编译、CLI 解析、`snapshot`/`status`/`presets`、`VERSION`↔`--help`↔`CHANGELOG.md`↔cover 模板一致；§2d 在临时裸仓真 `git push` 驱动 `.githooks/pre-push` | 退出码 0 = 全 PASS |
| `tests/qa.sh`（core + gui） | 触及 GUI/菜单/动画/电量/热压/持久化/状态栏行为，以及每次发版前 | 同上 + 真启动实例；需活跃 WindowServer，全局单份 | 退出码 0 且无涉改动的 `NOTE` |
| `tests/qa.sh --launcher` | 改 `awake` 启动器时（§1：只信号自己启动的 PID，有常驻实例则 `NOTE`） | 单例守卫、`build` 原子替换 | 退出码 0 且 §6 无 `NOTE`；`NOTE` 即未取证 |
| 人工菜单走查 | 改 `NSMenu` 排布/文案 | 真实菜单 | 人记录的前后 diff |
| `.githooks/pre-push` | 每次 push，自动 | 本次推送的 ref 更新：推 `refs/heads/main` 且 `VERSION` 相对远端变了 → `refs/tags/v<VERSION>` 必须在同一次推送，或已在真实推送目标且未被同一次推送删除，解引用后等于推送的 `main` SHA（实现细节见钩子文件头） | `tests/test-pre-push-hook.sh`（随 `tests/qa.sh --core` 跑）在临时裸仓真 `git push`，红例另证远端 ref 未动：未改 VERSION 绿 · 漏 tag 红 · tag 同 SHA 绿 · tag 指旧提交红 · tag 已在远端绿 · 同推删 tag 红 · tag 只在拉取地址不在推送目标红 · tag 只在推送目标绿 · 本地对象替换伪造 VERSION 红 |
| GitHub Actions `ci.yml` | 手动 `workflow_dispatch`（自动触发已关，省 macOS 配额） | core 必过，gui 尽力 | 不作本地门禁的替代 |

**钩子激活（每个 clone 一次，Master 批准后在主仓执行）：** `git config core.hooksPath .githooks`。`--no-verify` 是 Master 显式越权，不是常规路径。

## 5. 发布、交付终态与失败恢复

**发版**（semver 依 `CHANGELOG.md` 顶部 Public API；版本单源 `VERSION`，原理见 `docs/ARCHITECTURE.md` §13）。版本号随本次变更提交一起改，不另开 release 提交：

1. `VERSION` 升号；`CHANGELOG.md` 的 `[Unreleased]` 移入 `## [X.Y.Z] - YYYY-MM-DD`。
2. 改了 cover 上可见的行为 → 更新 `docs/media/cover.html`；线上重部署走 `publish-cover` 技能，需 Master 确认。
3. 发版提交上跑全量 `tests/qa.sh`（§4），全 PASS、无涉改动的 `NOTE`、无 `caffeinate` 泄漏。
4. 在该提交上打 `vX.Y.Z`；tag 之后不再往这个版本追加行为改动（tag 管提示，分支管代码，后补的修复只能靠下一个版本送达）。永不重打已发布 tag，永不 force。
5. 获本会话授权后，显式 refspec 原子推送：`git push --no-follow-tags --atomic origin <land-sha>:refs/heads/main refs/tags/vX.Y.Z:refs/tags/vX.Y.Z`。

**已交付判定（看远端，不看本地）：**

- `git ls-remote --exit-code origin refs/heads/main` 得 `<remote-sha>`，`git fetch origin <remote-sha> && git merge-base --is-ancestor <land-sha> <remote-sha>` 成立；**且**发版时
- `git ls-remote --tags origin refs/tags/vX.Y.Z 'refs/tags/vX.Y.Z^{}'` 解引用（有 `^{}` 取 `^{}`）等于 `<land-sha>`。缺 tag 时已安装副本永远看不到更新，**不得宣称 shipped**。

**失败恢复：** 钩子拒绝 → 补 tag 或把 tag 移到正确的未发布提交后重推，不 `--no-verify`；`--atomic` 下一个都没推上去。远端 main 已前进 → `git fetch` 后 rebase 重跑 §4，不 force。tag 已发布但指错 → 不重打，修复走下一个 PATCH。

**本机常驻升级**（Master 授权；严禁从工作区拷文件覆盖 `~/.local/share/co-awake`，只经 GitHub）：

1. 升级前记下 `awake status` 的 PID 与 Keep Awake 是否为无限期，以及 `launchctl print gui/$(id -u)/com.binle.coawake` 的 `arguments`（`CoAwake start` 之后的即烘焙参数；未注册则无）。
2. 已交付后执行 `curl -fsSL https://raw.githubusercontent.com/binlecode/co-awake/main/install.sh | BIN_DIR="$HOME/bin" bash -s -- --login`。本机启动器只链在 `~/bin/awake`（用户空间约定，见 `~/.agents/docs/ARCH-agent-toolkit.md` §3.2）；安装器默认 `BIN_DIR` 是 `~/.local/bin`，漏传会在那里再建一条链。`--login` 以默认参数重新注册登录项，此前烘焙的参数不保留：第 1 步记下的烘焙参数非空时，随即执行 `~/.local/share/co-awake/scripts/install-login-item.sh <这些参数>` 恢复（逐个参数加引号原样传入，含空格的参数不得拆开；只用安装目录的绝对路径，严禁用工作区副本，否则 launchd 常驻工作区二进制），恢复完成后再做第 3 步。
3. 验活进程而非磁盘：`awake --help` 只读磁盘 `VERSION`，证明不了常驻进程已换新。`launchctl print gui/$(id -u)/com.binle.coawake` 须 `state = running` 且 `pid` 为新进程，`ps -p <pid> -o lstart` 为刚才。旧实例若由 CLI detached 或应用内自重启拉起（非 launchd 托管），`bootout` 杀不到它，新 `CoAwake start` 撞单例输出 `{"action":"unchanged"}` 退出，旧版继续驻留。
4. 仍是旧 PID → `kill <old_pid>`（只杀该 PID），`launchctl kickstart gui/$(id -u)/com.binle.coawake`，再验第 3 步；原先为无限期 Keep Awake 则补 `awake --keep-awake on`。
