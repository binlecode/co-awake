# AGENTS.md

本仓唯一本地规则与生命周期正本，`CLAUDE.md` 是指向本文的符号链接。全局规则与品味见 `~/.agents/AGENTS.md` 与 `~/.agents/TASTE.md`。用户概览见 `README.md`，架构与文档路由正本见 `docs/ARCHITECTURE.md` §0，未决排期见 `docs/ROADMAP.md`。

## 1. 拍板、审校与工作方式

**Master 拍板（只有这些停下来等人）：**

- **单向门 PLAN**：仅当涉及单向门且有多种可行设计时立 `docs/PLAN-<topic>.md`，锁 SHA 后再写代码。单向门包括 CLI 动词/旗标/输出 Schema（`CHANGELOG.md` 顶部 Public API）、`state.json` Schema、5% 电量底线与释放语义、遥测无特权边界、对外发布面（cover 页与安装器协议）。完工同变更集将裁决吸收进 `docs/ARCHITECTURE.md`（现行态、原因与重开条件），`git rm` PLAN 并销 `docs/ROADMAP.md` 对应行。
- **流程变更**：改 `AGENTS.md`、`.githooks/`、`.github/workflows/ci.yml`，或 `tests/qa.sh` 的门禁骨架（档位选择、计数判定、退出码、宿主态哨兵、§6 进程安全）。固定变更集按改前 `AGENTS.md` 经独立审校后由 Master 批；纯删减或收窄检查、审校或门禁（放宽豁免算删减，收窄豁免不算）在提交说明标 `removal-only`，由 Master 单独确认即可。
- **对外与破坏性动作**：`git push`、`publish-cover` 线上部署、本机 `install.sh --login` 常驻升级、第 2 轮审校后仍 `BLOCKED`。

**工作方式：** 单人仓，小改可直接在 `main` 上做；并发会话或审校隔离时开旁置 worktree `../co-awake-wt-<slug>`，以 `git merge --ff-only` 线性落回 `main`。

**独立审校范围：** 变更集触及 `awake`、`install.sh`、`uninstall.sh`、`scripts/`、上述流程文件、`CHANGELOG.md` 顶部 Public API 段、`CoAwake.swift` 的 `PersistedState`、`docs/media/cover.html` 或 `.agents/skills/publish-cover/` 时，须经干净上下文独立审校（最多 2 轮，只传 diff 与契约，发现按危害报 `位置 · 反例 · 后果 · 维度`，结论只写 `READY` 或 `BLOCKED`；审校者独立跑适用的最高档门禁，不读实现者日志）。其余改动免审，但触及 `CoAwake.swift` 须跑全量 `tests/qa.sh`。

## 2. 不可逾越红线

1. **单文件无包架构**：业务逻辑集中于 `CoAwake.swift`，零外部依赖，`swiftc -O -strict-concurrency=complete` 零警告编译，类均标注 `@MainActor`；不引入 Xcode 项目、SwiftPM 或 CocoaPods。
2. **原子重命名编译**：`awake build` 必须先编至临时路径再 `mv` 原子替换，严禁原地覆盖 Mach-O，否则导致运行中进程崩溃。
3. **单例分流与探测**：`start` 路径的单例探测（`pgrep -U "$(id -u)"`）严格在 `compile_if_stale` 之前；`build` 与只读/信号命令按 `docs/ARCHITECTURE.md` §2 直接分流，不参与单例互斥。
4. **真实二进制、一用例一契约**：`tests/qa.sh` 是唯一测试套件，驱动真实二进制断言可观测副作用，严禁复制业务代码或替身用例；每个用例守护一条具名契约。测试钩子只用无侵入环境变量（见 `docs/ARCHITECTURE.md` §11.3）：`FORCE_THERMAL` 仅供显示，严禁回流自限流与功耗判定；`LOG_*` 只读不回写；手动 GUI 验证须指定独立 `CO_AWAKE_STATE_FILE`。
5. **无特权只读遥测与纯用户态**：遥测仅限无特权 Mach / IOKit / SMC / IOReport 接口，严禁请求 root 或通过 `pmset` 篡改系统电源配置；Keep Awake 只通过绑定自身 PID 的 `caffeinate -di -w <pid>`（允许息屏时 `-i -w <pid>`）实现。
6. **5% 硬件电池底线**：电量 ≤ 5% 时强制释放 Keep Awake，任何 CLI 参数、状态恢复或菜单操作均不得绕过。
7. **状态持久化单写者**：`state.json` 只能由 `persistState()` 统一写入，`StateStore` 无写方法，不得重新加回。
8. **动词 CLI 与单一输出契约**：首参只放动词（`start`·`status`·`snapshot`·`presets`·`toggle`·`build`）；输出只有一份物理单位 Schema，缺读数一律缺键（不补 0 或 null）；严禁新增兼容别名。
9. **脚本兼容性**：启动器与周边脚本严格兼容 `/bin/bash` 3.2 与 macOS 原生 `/bin/zsh`。
10. **本机安装只经 GitHub 升级**：严禁从工作区覆盖 `~/.local/share/co-awake`，升级与活进程验真见 §4。

## 3. 常用命令与验收门禁

```bash
# 首次 clone 启用版本化钩子（pre-push 校验 VERSION 变更与 v<VERSION> tag 一致）
git config core.hooksPath .githooks

# 启动与查询（首参为动词，缺省即 start；已有实例时 start exit 1）
./awake                          # start：后台运行
./awake --foreground             # 前台运行
./awake snapshot                 # 单行 JSON 物理快照（无 GUI / 无编译）
./awake status                   # 单行 JSON 常驻与 Keep Awake 状态
./awake presets                  # 单行 JSON 内置预设
./awake toggle                   # 发 SIGUSR1 切换常驻实例 Keep Awake
./awake --help                   # 由二进制生成

# 编译与快速检查
./awake build                    # 源码更新时原子编译，不启动
swiftc -O -strict-concurrency=complete CoAwake.swift -o tmp/coaware-check

# 分档 QA 门禁（--all ⊃ 全量 ⊃ --core；每次只跑适用的最高档一次）
tests/qa.sh --core               # 每个变更集（无 WindowServer 依赖）
tests/qa.sh                      # 触及 CoAwake.swift / GUI / 电量 / 热压 / 持久化及每次发版前
tests/qa.sh --all                # 改 awake 时；只信号自启 PID，singleton=true 时 §6 出 NOTE 不跑

# 无侵入调试钩子（全集见 docs/ARCHITECTURE.md §11.3）
CO_AWAKE_EXIT_AFTER=5 ./tmp/coaware-check --load-source memory
CO_AWAKE_FORCE_BATTERY=15:battery ./tmp/coaware-check --keep-awake 30m
CO_AWAKE_FORCE_THERMAL=serious ./tmp/coaware-check --load-source temperature
CO_AWAKE_LOG_ASSERTIONS=1 ./tmp/coaware-check 2>&1 | grep ASSERTIONS
```

- **证据纪律**：门禁日志只在干净检出（`git status --porcelain` 为空且 `HEAD` 即被测 SHA）上产出，整份存 `tmp/<gate>.log`。缺陷修复须附旧码或定点改坏的红日志。涉及本次改动的 `NOTE` 阻断发布，不是 PASS。
- **§6 与常驻实例**：`singleton=true` 时 `tests/qa.sh --all` 的 §6 输出 `NOTE` 并跳过，Agent 不得为此停掉本机常驻实例；确需取证时由 Master 停实例、跑完再用 `launchctl kickstart gui/$(id -u)/com.binle.coawake` 恢复并交回日志。
- **防睡眠进程泄漏检查**：确认所有 `/usr/bin/caffeinate -w <pid>` 对应的 `<pid>` 仍存活，无孤儿断言。

```bash
ps -axo command= | sed -n 's|^/usr/bin/caffeinate .*-w \([0-9][0-9]*\).*|\1|p' | while read -r pid; do
  ps -p "$pid" >/dev/null 2>&1 || echo "  LEAK: caffeinate -w $pid"; done
```

## 4. 发版、交付判定与本机常驻升级

- **发版**：版本单源 `VERSION`，随本次变更提交同改 `VERSION` 与 `CHANGELOG.md`（不另开 release 提交；改了 cover 可见行为同步 `docs/media/cover.html`，线上部署走 `publish-cover` 技能）。全量 `tests/qa.sh` 全绿且无 `caffeinate` 泄漏后打 `vX.Y.Z` tag（永不重打），获本会话授权后原子推送：`git push --no-follow-tags --atomic origin <land-sha>:refs/heads/main refs/tags/vX.Y.Z:refs/tags/vX.Y.Z`。
- **交付判定**：以远端为准。用 `git ls-remote --exit-code origin refs/heads/main` 与 `git merge-base --is-ancestor` 核验 `<land-sha>` 已入远端 `main`；发版时再核验 `git ls-remote --tags origin refs/tags/vX.Y.Z 'refs/tags/vX.Y.Z^{}'` 解引用等于 `<land-sha>`。
- **本机常驻升级**（Master 授权且远端已交付后）：升级前记下 `awake status` 的 PID 与是否无限期保持，运行 `curl -fsSL https://raw.githubusercontent.com/binlecode/co-awake/main/install.sh | bash -s -- --login`（默认链接 `~/.local/bin/awake`）。用 `launchctl print gui/$(id -u)/com.binle.coawake` 确认 `state = running` 且为新 PID，并用 `ps -p <pid> -o lstart` 验活进程而非磁盘版本；若仍是旧 PID，仅 `kill <old_pid>` 后 `launchctl kickstart gui/$(id -u)/com.binle.coawake` 再验。原为无限期保持时由 Master 从菜单重开，并以 `/usr/bin/caffeinate` 含 `-w <新pid>` 确认。
- **文档现行态**：`docs/` 只写现行态（已裁决事项留现行结论、原因与重开条件），变更史只进 `CHANGELOG.md` 与 git。
