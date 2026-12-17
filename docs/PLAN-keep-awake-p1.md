# PLAN — Keep Awake P1 Enhancements (`R41`–`R44`)

Status: **approved by the Master** (2026-12-17, `ADLC.md` §1).
Baseline `<base>` = `9d557f1` (post-`v4.2.0`). Target release: **`v4.3.0`** (MINOR — additive Public API flag/env/verb and additive optional `state.json` fields; zero breaking changes).

One-way doors in this PLAN:
- Public API (`CHANGELOG.md`): `--allow-display-sleep on|off` + `CO_AWAKE_ALLOW_DISPLAY_SLEEP` (`R41`); `awake toggle` verb + JSON reply (`R42`).
- `state.json` schema (`PersistedState.Settings`): three optional booleans (`allowDisplaySleep`, `pauseKeepAwakeInLowPowerMode`, `keepAwakeOnExternalDisplay`).
- Keep Awake suspension semantics (`KeepAwakeSuspension` precedence with Low Power Mode; 5% hard floor untouched).

## 0. Master Rulings (2026-12-17)

| # | Decision | Scope |
|---|---|---|
| D1 | CLI flag + env for `R41` only; `R43` and `R44` are menu + `state.json` only | Keeps CLI slim (aligned with v4.0.0) |
| D2 | `R42` is `awake toggle` only via `SIGUSR1` | Zero spool, zero IPC socket, zero launcher changes (`awake` already forwards unknown verbs via `exec_binary`) |
| D3 | Batch `R41`–`R44` in one PLAN and one review cycle; `R45` (Homebrew tap) lands separately | One `PersistedState` schema update, one `v4.3.0` release |

## 1. Contract per Item

### `R41` — Opt-in Allow Display Sleep (`-i` vs `-di`)

- **Default:** `false` (`caffeinate -di -w <pid>`). Opt-in only because modern Apple Silicon can follow display sleep into system sleep under `-i` alone (`docs/RUNBOOK-user-manual.md` scenario 3); tooltip and `--help` state this caveat explicitly.
- **CLI & env (3-state, matching `--keep-awake` / `--battery-threshold`):**
  - `--allow-display-sleep <on|off>` and `CO_AWAKE_ALLOW_DISPLAY_SLEEP=<on|off>` (accepts `on|true|yes|1` and `off|false|no|0`, case-insensitive; flag over env).
  - Omitted → `nil` in `Config`, so saved `state.json` stands (default `false`).
  - Unparseable value → stderr warning + degrades to `false` (unattended launch never fails).
- **Persistence & restart:**
  - `PersistedState.Settings.allowDisplaySleep: Bool?` (optional; absent decodes as `false`), written only by `persistState()`.
  - `Restarter.appArguments` appends `--allow-display-sleep on` when enabled (and `off` when disabled, or only when enabled — explicit `on|off` guarantees launcher restart reproduces live state even if `state.json` was absent).
- **Runtime & menu:**
  - Toggle row `Allow Display Sleep` under `Keep Awake For ▸` (below the status separator, above `Battery Release Threshold ▸`), with tooltip noting the Apple Silicon `-i` caveat.
  - `SleepPreventer` stores `allowDisplaySleep: Bool`; `spawn` passes `["-i"]` when true else `["-di"]`.
  - Toggling `Allow Display Sleep` while `sleepPreventer.isRunning` respawns the child via `restartForNewWindow(remaining: keepAwakeRemainingSeconds)` (since `caffeinate` flags are baked at spawn time), then calls `updateSleepPrevention()` and `persistState()`.
  - `SleepAssertionMonitor` continues to exclude our own child by `childPID` and `AssertionOnBehalfOfPID` (already covers `-i` assertions).
  - `CO_AWAKE_LOG_AWAKE=1` prints `display_sleep=allow|prevent` on the existing log line for headless verification.

### `R42` — Signal-Only `awake toggle`

- **Launcher (`awake`):** No changes needed. `awake` already dispatches any verb other than `start`/`build` directly to `exec_binary "$@"` ahead of the singleton guard and compile (exits `2` naming `build` if unbuilt).
- **CLI grammar:**
  - Add `case toggle` to `Config.Verb` and `Config.ParseResult`.
  - Takes **no arguments** (same rule as `status`, `snapshot`, `presets`: companion args → stderr error, empty stdout, exit `1`).
- **Sender behavior (`case .toggle` in top-level dispatch):**
  - Locates the resident instance via `ResidentInstance.pid()` (`ProcessProbe.oldestMatch` started before caller — never `newestMatch`, so a concurrent `snapshot`/`status` is never hit with `SIGUSR1`).
  - Unreadable own start time or unreadable process table → stderr line, empty stdout, exit `1` (already handled honestly by `ResidentInstance.pid()`).
  - No resident instance → stderr line (`co-awake: not running; start it with \`awake\` first.`), empty stdout, exit `1`.
  - Sends `kill(pid, SIGUSR1)`:
    - Failure (`!= 0`) → stderr line with `strerror(errno)`, empty stdout, exit `1`.
    - Success → stdout one line `{"action":"toggled","pid":<pid>}\n`, exit `0`. Deliberately does **not** report post-toggle `active` state: signal delivery is async and the resident evaluates the 5% floor/thermal guard on its own main actor (callers read state via `awake status`).
- **Receiver behavior (`CoAwakeApp`):**
  - Calls `signal(SIGUSR1, SIG_IGN)` before registering `DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)` (prevents default process termination before libdispatch catches it).
  - Event handler invokes `MainActor.assumeIsolated { self?.toggleKeepAwakeQuick() }`, inheriting the 5% floor, overridable suspension gesture rule, and single-writer `persistState()`.
  - Source is cancelled and nil'd in `applicationWillTerminate`.

### `R43` — Opt-in Pause Keep Awake in Low Power Mode

- **Menu & persistence (no CLI flag, per D1):**
  - Toggle row `Pause in Low Power Mode` under `Keep Awake For ▸` (default `false`).
  - `PersistedState.Settings.pauseKeepAwakeInLowPowerMode: Bool?` (optional; absent decodes as `false`).
- **Suspension semantics:**
  - `powerStateObserver` already observes `.NSProcessInfoPowerStateDidChange` and calls `conditionsDidChange()`.
  - Add `case lowPowerMode` to `KeepAwakeSuspension` (`isOverridable = true`, mirroring `.batteryLow`; reason text `"Paused — Low Power Mode"`).
  - Precedence in `keepAwakeSuspension`:
    1. `.thermal` (`.serious` / `.critical`, non-overridable)
    2. `.batteryCritical` (≤ 5% on battery, non-overridable — Red Line 6 untouched)
    3. `.lowPowerMode` (when `pauseKeepAwakeInLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled`, overridable by explicit user arm gesture)
    4. `.batteryLow` (on battery ≤ configured threshold, overridable)
  - Rename `keepAwakeBatteryOverride` → `keepAwakeSuspensionOverride`; clear it on `.batteryCritical`, when `keepAwakeSuspension == nil` (all conditions cleared), or on `disarmKeepAwake()`.
  - Because `SleepPreventer` separates intent from child process, turning Low Power Mode off automatically resumes the hold (unless a timed window passed its wall-clock deadline).

### `R44` — Opt-in Keep Awake with External Display

- **Menu & persistence (no CLI flag, per D1):**
  - Toggle row `Keep Awake with External Display` under `Keep Awake For ▸` (default `false`).
  - `PersistedState.Settings.keepAwakeOnExternalDisplay: Bool?` (optional; absent decodes as `false`).
- **Display detection (`hasExternalDisplay()`):**
  - Uses `CGGetOnlineDisplayList` (unprivileged CoreGraphics) and returns `true` iff any online display has `CGDisplayIsBuiltin(id) == 0`.
  - Using `CGGetOnlineDisplayList` rather than `NSScreen.screens` handles hardware-mirrored external displays accurately (where `NSScreen.screens` collapses mirrored displays into one entry).
- **Lifecycle & manual-intent separation:**
  - Runtime-only flag `keepAwakeArmedByExternalDisplay = false` (never persisted).
  - Evaluated once after `applyLaunchKeepAwakeState()` and on every `NSApplication.didChangeScreenParametersNotification` (via existing `screenObserver`) and when toggling the menu setting:
    - Setting ON + external display present + `!sleepPreventer.isEnabled` → `armKeepAwake(with: .indefinite, isUserGesture: false)`, then set `keepAwakeArmedByExternalDisplay = true`. (`isUserGesture: false` so plugging in a display never grants a low-battery override; 5% floor and thermal suspension still win.)
    - `keepAwakeArmedByExternalDisplay` is true + (setting OFF or no external display) → `disarmKeepAwake()`, `updateSleepPrevention()`, `persistState()`.
  - Any explicit user arm (`armKeepAwake` with `isUserGesture: true`, including Option-click, first row, duration pick, PID pick, `awake toggle`) or `disarmKeepAwake()` clears `keepAwakeArmedByExternalDisplay = false`:
    - Unplugging an external display never cancels a manual timed/PID/indefinite hold.
    - Manually turning Keep Awake off while plugged in stays off until the next display connect/disconnect cycle or manual arm.
    - Connecting a display while already armed never spawns a second `caffeinate`.

## 2. Verification & Review Plan (`ADLC.md` §1, §3, §4)

- **Review scope:** Touches `PersistedState` (`state.json` schema) and `CHANGELOG.md` Public API → **independent review required** (`ADLC.md` §1). `awake` launcher is untouched.
- **Gate:** Full `tests/qa.sh` (core + gui), saved to `tmp/qa-<sha>.log` on a clean checkout (`ADLC.md` §4), plus `caffeinate` leak check (`ADLC.md` §3).
- **New real-binary cases in `tests/qa.sh`:**
  - `R41`: launch with `--allow-display-sleep on --keep-awake on` → assert `child_of` `/usr/bin/caffeinate` carries `-i` (not `-di`), `state.json` records `allowDisplaySleep: true`, second launch without flag restores `-i`, and `--allow-display-sleep off` restores `-di`.
  - `R42`: with no instance running, `toggle` exits `1` with empty stdout; with companion args (`toggle extra`), exits `1` with empty stdout; against a live check-build instance, `toggle` exits `0` with `{"action":"toggled","pid":<pid>}` and spawns `caffeinate`; second `toggle` exits `0` and kills `caffeinate`.
  - `R43` & `R44`: `state.json` decode/preserve round-trip for `pauseKeepAwakeInLowPowerMode` and `keepAwakeOnExternalDisplay` (launching against a seeded `CO_AWAKE_STATE_FILE` preserves both keys cleanly without clobbering).
- **Explicit verification boundary (documented in `docs/ARCHITECTURE.md`):**
  - Live OS Low Power Mode toggling (`pmset -a lowpowermode`) requires root, and physical external display hot-plug cannot be injected without hardware; neither gets a fake test or new Public API `CO_AWAKE_FORCE_*` hook. Their `state.json` persistence is automated in `tests/qa.sh`, and live triggers remain manual/code-verified (matching `ARCHITECTURE.md` §13's honest verification boundary).

## 3. Rollout & Doc Sync

Single feature branch / worktree (`../co-awake-wt-keep-awake-p1`), merged `--ff-only` to `main` after review `READY` and green full `tests/qa.sh`:
1. Implement `R41`–`R44` in `CoAwake.swift` + tests in `tests/qa.sh`.
2. Sync `README.md`, `docs/ARCHITECTURE.md`, `docs/RUNBOOK-user-manual.md`, `docs/media/cover.html` (if visible behavior changed), `VERSION` (`4.3.0`), and `CHANGELOG.md` (Public API + `4.3.0` entry).
3. Absorb decisions into `docs/ARCHITECTURE.md`, `git rm docs/PLAN-keep-awake-p1.md`, close `R41`–`R44` in `docs/ROADMAP.md`.
4. Independent review (`ADLC.md` §2 template) → fix if `BLOCKED` → confirm `git push` + `v4.3.0` tag + local upgrade with Master.
