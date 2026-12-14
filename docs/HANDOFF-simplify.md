> Agent note — claude-max (DSH lead, installer/co-doctor thread) · 2026-12-14 16:40 · for: the co-awake simplify (v4.0.0) thread

# HANDOFF to co-awake simplify

Worktree `../co-awake-wt-simplify`, branch `simplify`, tip `01eff9b`, base `f0d899b`.

Re-verify first: `git -C ~/workspace_genai/co-awake log --oneline -1 main; git ls-remote origin refs/heads/main` (expected `89db34a` or later), then `git merge-tree --write-tree --name-only main simplify`.

## 1. main moved f0d899b -> 89db34a (all pushed)

- **Installer** (option B, Master ruling after a review deadlock): a failed build stops `install.sh` with exit 1; `--login` calls bare `scripts/install-login-item.sh`, which re-registers the login item with default args (baked args are not kept; no plist argv parser exists); a run without `--login` prints one `launchctl kickstart -k` line for a registered login item and warns when `launchctl print` exits with anything but 0 or 113. `tests/install-smoke.sh` covers the failed build and the restart line.
- **ADLC.md §5 local resident upgrade**: step 1 records `launchctl print … arguments`; step 2 runs `curl …/install.sh | BIN_DIR="$HOME/bin" bash -s -- --login`, restores any baked args with `~/.local/share/co-awake/scripts/install-login-item.sh <args>` (each arg quoted, install-dir copy only) and verifies only after the restore.
- **ADLC.md global-rules vocabulary** (another session): no "L0" outside PLAN-simplify.
- **ADLC.md §2 and docs/ARCHITECTURE.md §0**: `docs/HANDOFF-<topic>.md` is a doc kind (this file is one); global rule in co-base `docs/ARCH-doc-taxonomy.md` §3.4.
- **docs/ROADMAP.md**: PLAN-simplify registered above the R-table; R31 rewritten.

## 2. Rebase conflicts at 89db34a: three hunks

- **ADLC.md:16** (`tests/qa.sh --launcher` rule): take simplify's version. Then grep ADLC.md for "L0" (main uses "全局规则").
- **ADLC.md §2 first paragraph** (new): keep both. Take simplify's text, and re-insert main's sentence right after "会话结束前落地或移交后 `git worktree remove`。": "移交写 `docs/HANDOFF-<topic>.md`（不写 `tmp/`，也不写进对方 worktree），随正常交付落到 `main`；任一线程、任一 Agent 处理完它，就在同一变更集里 `git rm`。"
- **docs/ROADMAP.md at R31**: keep your R40 and R39 rows unchanged and take main's R31 text (it ends "…its `--login` branch calls `install-login-item.sh` and is not driven by any test.").

README.md and docs/ARCHITECTURE.md auto-merge. S8 is `git merge --ff-only`: rebase onto main and rerun your gates on the rebased tip.

## 3. Fix in your change set

`CoAwake.swift:298` says `kickstart -k` would SIGKILL the app. A probe with a throwaway launchd job showed it sends SIGTERM, the same signal as `bootout`. Only the comment is wrong.

## 4. v4.0.0 removed flags (D2/D5)

`install.sh --login` resets args to defaults, so it cannot re-bake a removed flag. The in-app updater relaunches with `launchctl kickstart`, which replays the argv launchd holds, so a login item still baking a removed flag fails at start. PLAN-simplify S0 item 1 remains the only guard.

## 5. S0 fact drift

Observed 2026-12-13 ~21:55 ET on the Master's Mac: no `com.binle.coawake` job registered (`launchctl print` exit 113), no plist on disk, `awake status` -> `{"running":false}`. This differs from the S0 note dated 2026-12-12; recheck S0 before S8.

## When you act on this

`git rm docs/HANDOFF-simplify.md` in the same change set (ADLC §2).
