# ROADMAP

The product tracker: candidate backlog (`R<n>`). Shipped work, architectural invariants, and subsystem boundaries (including declined proposals and re-open triggers) are documented as-built in `docs/ARCHITECTURE.md`.

Items are `R<n>`, assigned once, never reused. **P1** user-visible defect or silent failure · **P2**
real capability gap · **P3** nice to have · **P4** parity for its own sake. Nothing here is a
commitment or a date.

Keep this at tracking altitude — item, priority, blocker, and any catch an implementer would trip
over. Design and technical rationale live in `docs/ARCHITECTURE.md`; release history lives in `CHANGELOG.md`
and git. Refer to code by **symbol, never by line number** — anchors rot every release.

---

## Open

Ordered by ROI, highest first — value against cost, not just the priority band. Each row is one line of
tracking: what is wrong, and where the design lives. Mechanism, schema, parameters and verification live
in the design the row points to — never restated here.

| ID | Item | Pri | Blocked by |
|---|---|---|---|
| R41 | **Keep Awake has no allow-display-sleep (`-i`) mode.** `SleepPreventer.spawn` hardcodes `caffeinate -di -w <pid>`, so GUI/CLI Keep Awake always keeps the screen lit and forces display-off holds to raw terminal `caffeinate -i -w <pid>`. Design: `docs/PLAN-keep-awake-p1.md` (CLI `--allow-display-sleep on\|off` + env, menu toggle, `PersistedState.Settings.allowDisplaySleep`, default `-di` with Apple Silicon `-i` caveat). | P1 | Master approval of `docs/PLAN-keep-awake-p1.md` |
| R42 | **No lightweight external toggle for a running instance (`awake toggle`).** General live-settings forwarding was removed in v4.1.0 (`docs/ARCHITECTURE.md` §8.4), leaving Raycast/Alfred/shell hotkey users with no way to flip Keep Awake without killing and restarting. Design: `docs/PLAN-keep-awake-p1.md` (signal-only `awake toggle` via `SIGUSR1` → `toggleKeepAwakeQuick()`, zero launcher/spool changes). | P1 | Master approval of `docs/PLAN-keep-awake-p1.md` |
| R43 | **Keep Awake does not optionally pause in Low Power Mode.** `powerStateObserver` already listens to `.NSProcessInfoPowerStateDidChange` and calls `conditionsDidChange()`, but only throttles animation speed. Design: `docs/PLAN-keep-awake-p1.md` (menu + `PersistedState.Settings` only, opt-in `.lowPowerMode` case in `KeepAwakeSuspension`, 5% floor untouched). | P1 | Master approval of `docs/PLAN-keep-awake-p1.md` |
| R44 | **No auto Keep Awake when an external display is connected.** `screenObserver` already listens to `NSApplication.didChangeScreenParametersNotification`. Design: `docs/PLAN-keep-awake-p1.md` (menu + `PersistedState.Settings` only, `CGGetOnlineDisplayList` + `CGDisplayIsBuiltin == 0` for extended & mirrored displays, auto-armed vs manual intent separated). | P1 | Master approval of `docs/PLAN-keep-awake-p1.md` |
| R45 | **Install and upgrade require manual `curl \| bash` + git checkout management.** Red Line 1 keeps the app single-file unbundled Swift (no `.app`/notarization), but distribution friction can drop sharply via a Homebrew tap formula (`brew install binlecode/tap/co-awake`) packaging the tagged GitHub release tarball as-is (Master ruling 2026-12-17), compiling `CoAwake.swift` with `swiftc -O -strict-concurrency=complete` at install time into Homebrew `libexec`/`bin`. Catches: `awake` must treat a pre-built read-only Cellar binary as up to date instead of trying to compile into `libexec/build/` (in-app update row already hides outside `.git` per `docs/ARCHITECTURE.md` §9.2); `awake` launcher changes require independent review (`ADLC.md` §1). | P1 | `awake` launcher review (`ADLC.md` §1); tap repo creation |
| R33 | **The cover audit cannot see a runtime-built GIF name.** `build-cover-dist.sh` collects GIFs by a static `gifs/<name>.gif` grep, so a name assembled in script is never bundled while the audit still reports ALL PASS. The cover now writes every name literally; hand-off: make the audit fail on a `gifs/` reference it cannot resolve to a literal file. | P3 | — |
| R37 | **`build-visuals` mixes path bases.** Its "Design page" step runs `.agents/skills/publish-cover/scripts/build-cover-dist.sh` relative to the repo root while its other commands are relative to the skill directory, so that step works only from the repo root. | P3 | — |
| R31 | **Install and login-item scripts have no automated coverage.** `install.sh`, `uninstall.sh` and `scripts/*-login-item.sh` are checked only by the release's own `install.sh --login` on the Master's Mac; `tests/qa.sh` has no launchd isolation. | P3 | When an install regression ships |
