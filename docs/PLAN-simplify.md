# PLAN — simplification and cleanup (v4.0.0)

Status: **approved** by the Master, locked at `f0d899b`; amended 2026-12-13 by D13–D16 and 2026-12-15 by D17 below
(Master decisions in session). One-way doors: CLI flags, env vars, `state.json` schema, `snapshot`
schema, cover page. Baseline `<base>` = `7ff68b1` (v3.3.3); implementation follows `ADLC.md`.

## 0. Verdict

The core is sound: one file, unprivileged reads, PID-bound `caffeinate`, single writer, real-binary
tests. The overengineering is at the edges, and most of it is not code:

| Area | Size today | Problem |
|---|---|---|
| `docs/ARCHITECTURE.md` | 1,557 lines (code is 8,431) | Changelog-style lineage (§12), anecdotes, declined-proposal tables, facts restated from `--help` / `CHANGELOG.md` / L0 taxonomy |
| Compat shims | ~25 retired env names, 8 retired spellings, 2 state migrations, launcher `sed` over Swift source | Bridges for renames finished in v2.4.1 / v3.0.0; source of R34, R35, R36 |
| `start` forwarding | spool + `SIGUSR1` + exit 3 + `--extra` argv sniffing | `--extra` adds argv parsing of other processes; target choice is wrong for a booting instance (R32, P1) |
| Low-value features | `--speed-multiplier`, `--show-all-sources`, Indicator Bar Tint, two `Custom…` prompts, ANE source, GPU Renderer/Tiler split | Each adds flags, env, menu rows, persisted fields, docs and tests for little decision value |
| Interpreted `swift` fallback | launcher branch | A failed build silently runs an unguarded, differently-named process: a fallback that hides a failure |
| Process | every `tests/qa.sh` edit is a process change; `--launcher` is Master-only because cleanup uses `pkill` | Turns ordinary test work into approval rounds; blocks R32 acceptance on the Master |

Expected effect: Swift shrinks by roughly 650–750 lines (~8%, an estimate from symbol sizes, not a
diff). The bigger wins are docs (target ARCHITECTURE ≤ 700 lines), test-script weight, and
fewer approval round-trips. This is a MAJOR release: `v4.0.0`.

## 1. Decisions (from the Master's answers, plus mine with reasons)

| # | Decision | Reason |
|---|---|---|
| D1 | Keep self-update (`UpdateChecker`, `Builder`, `Restarter`) unchanged except params removed by D5 | Master: keep as is |
| D2 | Keep forwarding behavior; fix R32 by start-time rule; delete `--extra` | Master: simplify mechanism, keep behavior |
| D3 | **Keep** the launcher `pgrep` guard and the exit-3 handshake | Collapsing them moves the singleton guard into the binary, which rewrites `AGENTS.md` red line 3 and the compile-before-guard ordering. After D2 the handshake is one `if`; not worth a red-line change |
| D4 | Delete every compat shim | Master: delete all |
| D5 | Delete `--speed-multiplier`, `--show-all-sources`, `CO_AWAKE_SHOW_ALL`, and their menu toggles | Master allowed; launch-only set shrinks to `--no-update-check`, `--foreground` |
| D6 | Delete Indicator Bar Tint; one fixed track-line color (current default, Dusty Teal) | Master allowed; tone/shape 3-tier indicator stays |
| D7 | Delete both `Custom…` prompts; keep CLI values | Master allowed; `--keep-awake 1h30m` and `--battery-threshold 25` still work |
| D8 | Delete the **ANE source** (`ane_w`) and the **GPU Renderer/Tiler split** (`gpu_rend_pct`, `gpu_tiler_pct`) | No skill or doc reads these keys (grep of `~/.agents/skills`, `~/.agents/docs`). The private `IOReport` binding stays anyway (GPU `GPUPH` and bandwidth use it), so ANE removal saves its own reader, not the binding |
| D9 | **Keep** DRAM bandwidth (`bw_gbps`) and the CPU P/E split | L0 routes "DRAM bus bandwidth" questions to `awake snapshot`; P/E costs no extra syscall (reads the Mach array in hand) |
| D10 | Delete the interpreted `swift` fallback; a failed build exits non-zero and launches nothing | L0: fail loudly, no plausible-looking fallback; also removes the unguarded-singleton exception |
| D11 | `snapshot` `v` becomes `2` | `ARCHITECTURE.md` §4.7: removing a key is a version bump. One bump for all removals in D8 |
| D12 | Land all code stages together as `v4.0.0` from a worktree | Self-update pulls `main` HEAD; a half-simplified `main` must never be what an update lands |
| D13 | A bad `--display` and a bad `CO_AWAKE_DISPLAY` both warn and degrade to `gif` at launch; both stay strict (exit 1) on forward | Master, 2026-12-13. Matches "strict forward, forgiving launch" and `--load-source`; a bad baked flag must not leave the menu bar empty |
| D14 | Remove `CO_AWAKE_UPDATE_CHECK`; reclassify `CO_AWAKE_BIN_NAME` as launcher→binary plumbing (like `CO_AWAKE_FORWARD_ONLY`), not Public API; keep `CO_AWAKE_LOG_FILE` and add one detached-launch case; assert presets `title` | Master, 2026-12-13. Public API without a test is either tested or dropped |
| D15 | Remove `CO_AWAKE_LOG_BATTERY_DIAGNOSTICS` | Master, 2026-12-13. `snapshot` exposes the same reading (`battery_health_pct`, `battery_cycles`), which becomes the test |
| D16 | S3–S6 plus the `tests/qa.sh` contract pruning land as **one deletion change set with one review**; gate wall time measured before/after on this Mac | Master, 2026-12-13. Per-stage reviews mostly re-checked deletions |
| D17 | Drop the manual menu walk and any post-upgrade menu check; delete `tests/menu-dump.applescript`; the menu itself is declared unverified | Master, 2026-12-15. Human menu checks were noise; scripted effects cover the behavior |

## 2. Stages

Work in `../co-awake-wt-simplify`. S1 and S2 were reviewed per stage; S3–S6 form one change set
with one review (D16), whose test side follows the contract table (one case per Public API /
red-line contract, cheapest observing tier, a pinned mutation red log for each case added, merged
or rewritten; timing asserts report NOTE). `git merge --ff-only` to `main` only at S8. Each stage removes its
`docs/`, `README.md`, `RUNBOOK`, help text and `tests/qa.sh` references in the same change set
(`doc-drift`).

### S0 — Preconditions (no code)

1. On every known install: `launchctl print gui/$(id -u)/com.binle.coawake` argv uses none of the
   flags removed in D2/D5 or a retired spelling (`ARCHITECTURE.md` §11.2 "Retiring a spelling").
   `scripts/install-login-item.sh` bakes every argument it is given after `start` into
   `ProgramArguments`, so the loaded argv is the only proof. If any install carries a removed flag,
   re-run `install-login-item.sh` without it **before** S8 ships. Since `main` `f17cce6`,
   `install.sh --login` re-registers with default args, so it cannot re-bake a removed flag; but the
   in-app updater relaunches with `launchctl kickstart`, which replays the argv launchd already
   holds, so this check is the only guard against a login item failing at start on a removed flag.
   Checked 2026-12-12 on the Master's Mac: loaded argv is `…/co-awake/CoAwake start`, no flags.
   Drift: on 2026-12-13 ~21:55 ET and 2026-12-14 17:39 ET no `com.binle.coawake` job was
   registered and no plist was on disk (cause not established). **Recheck before S8.** Other
   installs, if any, are unchecked.
2. Baseline gate logs at `<base>`: `tests/qa.sh` full run → `tmp/qa-7ff68b1.log`.

### S1 — Process (first, so later test edits are ordinary review)

Process change: independent review under `git show 7ff68b1:ADLC.md`, then Master approves.

- `ADLC.md` §1: process approval covers the `tests/qa.sh` **harness** (tier selector, `section`/`pass`/
  `fail`/`note` helpers, exit-code logic) and `.githooks/`, `ci.yml`; new or changed test cases are
  ordinary reviewed changes.
- `tests/qa.sh --launcher`: replace `pkill CoAwake` cleanup with the PIDs the section started
  (recorded from `{"action":"started","pid":N}`), and give §6's bare `./awake --foreground` a
  `CO_AWAKE_EXIT_AFTER` bound (R32 hand-off item 2). Then drop the Master-only rule; agents may run it
  when no resident instance would be disturbed (the guard still sees the login item, so the section
  must stop with NOTE if a non-check instance is resident).

### S2 — R32 fix and `--extra` removal (P1)

- `IntentForwarder.residentInstance()`: accept only a match whose `ProcessProbe.startTime(of:)` is
  earlier than the caller's own start time. A booting instance then never adopts a younger process.
- Delete `--extra` end to end: `Config.extraInstance`, the `skipping:` closure,
  `ProcessProbe.arguments(of:)`, the `!config.extraInstance` branches (no-write mode, no drain),
  `Restarter.appArguments(extraInstance:)`, the launcher `allow_extra` path.
- Test: red-first case booting a check-build instance and running `status`/a forward during boot
  (red on `<base>`). Delete the `--extra` cases in §3k.
- Acceptance: `tests/qa.sh --launcher` (agent-runnable after S1).

### S3 — Compat shims (closes R34, R35, R36)

- Swift: `retiredSpellings`, `retiredEnvironment`, the `CO_AWARENESS_` prefix scan (both places),
  `PersistedState.Settings.labelMode`, `DisplayMode.fromSavedState(legacyLabel:)`,
  `StateStore.migrateLegacyDirectoryIfNeeded()`, `ProcessProbe.isLegacyWriterRunning()`, stale
  `CO_AWARENESS_*` comments.
- Launcher: the D2 refusal block (with its `sed` over `CoAwake.swift`) and the retired words in the
  pre-guard `case` (`--once|--status|--set|--precompile|--label|--no-detach|--detach`). They now get
  the binary's generic "unknown flag/command" error. Keep `-h|--help` pre-guard.
- Tests: delete §2 retired-spelling rows and launcher D2 rows; keep one unknown-flag and one
  unknown-command case.
- Old `state.json` files still decode: unknown keys are ignored by `JSONDecoder`, all fields optional.

### S4 — Launch-only flags and interpreted fallback

- Delete `--speed-multiplier`, `--show-all-sources`, `CO_AWAKE_SHOW_ALL`, their menu toggles and
  `MenuTitle` strings, `isAutoSpeed` branches, `Tuning.speedOverride*`, `Restarter.appArguments`
  params. Auto speed is the only speed.
- Launcher: delete the `swift` fallback, `swift_module_cache`, the `command -v swift` check;
  `compile_if_stale` failure → stderr + exit 1 on `start` as well as `build`.
- Tests that use `--speed-multiplier` today (checked against `tests/qa.sh`):
  - §2 non-positive value row and the §2 help-lists-every-flag loop: drop the removed flags.
  - §3 "fixed speed" and both "show-all-sources" launch rows: delete.
  - §3i case 4 ("annotation survives fixed-speed mode"): delete. With auto speed the only mode, the
    self-throttle row is never hidden by design, so the gap that case guards no longer exists. Cases
    1–3, 5 and 6 are unaffected.
  - §3k "a launch-only flag is refused and nothing changes": keep, using `--no-update-check`
    instead (still launch-only after D5).

### S5 — Menu cuts

- Tint: `KeepAwakeColor`, ten `Tuning.keepAwakeBar*Dark/Light` colors → one pair, the tint
  submenu, `activeKeepAwakeColor`, `usesColorBarTint`, `activeColorRaw` in render signatures,
  `PersistedState.KeepAwake.tint`.
- Custom: `promptCustomKeepAwakeDuration`, `promptCustomBatteryThreshold`, both `Custom…` items and
  the "value matching no row marks Custom…" logic. A CLI value matching no row: no row ticked; the
  parent title already shows the value (`: 25%`, countdown). Keep `PromptField` only if
  `promptKeepAwakeBoundProcess` still uses it.
- Evidence: none for the menu itself (D17); effects are covered by `tests/qa.sh`.

### S6 — Telemetry cuts and `snapshot` v2

- Delete `ANELoadMonitor`, `LoadSource.ane`, ANE `Tuning` constants and menu row, `ane_w`.
  `--load-source ane` / saved `"ane"` take the existing unknown-source paths (launch → cpu with
  warning; forward → exit 1). No shim.
- Delete GPU `Renderer/Tiler` fields, tooltip clause, `gpu_rend_pct`, `gpu_tiler_pct`.
- `snapshot` `v: 2`; update §2a cases and the schema table.

### S7 — Docs (review-exempt, same worktree)

- `docs/ARCHITECTURE.md` → ≤ 700 lines: delete §12 (lineage belongs in `CHANGELOG.md`), §0 taxonomy
  restatement (point to L0 `ARCH-doc-taxonomy.md`), §11.3 env table (help + CHANGELOG Public API
  own it), measurement anecdotes; each declined proposal becomes one line (decision · why · reopen).
- Fix rot found while reading: zsh-launcher diagram label `co-awake`, `/CoAwareness` comment in
  `awake`, `.claude/skills` symlink claim, "ten readers" counts.
- `README.md`, `RUNBOOK` (also R38), `CHANGELOG.md` Public API list, `docs/media/cover.html`
  (tint, ANE row, Custom rows).
- `tests/qa.sh` comments: trim rationale that restates ARCHITECTURE (466 comment lines today) in the
  sections each stage touched. No comment-only sweep of `CoAwake.swift`; comments shrink where
  code is deleted.

### S8 — Release v4.0.0

`ADLC.md` §5: `VERSION` 4.0.0, `CHANGELOG.md` `[4.0.0]` with a **Removed** list (every flag, env,
snapshot key, menu item), full `tests/qa.sh` + `--launcher` on the release commit, tag, atomic push
(Master authorizes), then resident upgrade per §5. Cover redeploy via `publish-cover` after Master
confirms. R33 (cover bundle misses `running-horse-black.gif`) should be fixed before this redeploy.

## 3. Roadmap effect

Closes R32 (S2), R34/R35/R36 (S3), R38 (S7). R31, R33, R37 stay open (out of scope; R33 gates the
S8 cover deploy).

## 4. Not changed

Self-update; spool + `SIGUSR1` forwarding; launcher `pgrep` guard and atomic rename; 5% floor and
threshold semantics; `status`/`presets` schemas; bandwidth and P/E; `LOG_*` / `FORCE_*` hooks (they
are the test oracle); single-file build.

## 5. Risks

- **Removing flags breaks a login item that bakes them** → S0 check; the binary refuses unknown
  flags at cold start, which would leave the menu bar empty.
- **`snapshot` v2** breaks any external consumer pinned to `v: 1` or reading `ane_w`/`gpu_*_pct`;
  none found in `~/.agents`, other repos not searched.
- **S1 broadens agent use of `--launcher`**: safe only once cleanup is PID-scoped; reviewer must
  verify no name-based kill remains.
- Line estimates are from symbol sizes, not a trial diff.
