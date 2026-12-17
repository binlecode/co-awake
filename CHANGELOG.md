# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Public API (what semver governs)

co-awake is a CLI-launched app; the surface that MAJOR / MINOR / PATCH bumps apply to is:

- **Launcher CLI** — the commands `start` (the default), `status`, `snapshot`, `presets`, `toggle` and
  `build`; the flags `--preset`, `--display`, `--load-source`, `--keep-awake`, `--keep-awake-pid`,
  `--allow-display-sleep`, `--battery-threshold`, `--no-update-check`, `--foreground`, `-h` / `--help`; and the `--load-source` and `--display` keyword sets.
- **The `start` reply** — `{"action":"started","pid":N,"log":"<path>"}` and its exit codes.
- **The `toggle` reply** — `{"action":"toggled","pid":N}` and its exit codes.
- **The `snapshot` schema** — its `v` contract version, and the meaning of every key it emits.
- **The `status` schema** — the meaning of every key it emits, and which keys are absent when.
- **The `presets` schema** — `default`, and each preset's `key` and `title`.
- **Environment variables** — `CO_AWAKE_PRESET`, `CO_AWAKE_LOAD_SOURCE`,
  `CO_AWAKE_DISPLAY`, `CO_AWAKE_KEEP_AWAKE`,
  `CO_AWAKE_KEEP_AWAKE_PID`, `CO_AWAKE_ALLOW_DISPLAY_SLEEP`,
  `CO_AWAKE_BATTERY_THRESHOLD`, `CO_AWAKE_LOG_FILE`, and the debug/QA hooks
  `CO_AWAKE_EXIT_AFTER`, `CO_AWAKE_FORCE_UNAVAILABLE`,
  `CO_AWAKE_FORCE_BATTERY`, `CO_AWAKE_STATE_FILE`,
  `CO_AWAKE_LOG_SLOTS`, `CO_AWAKE_LOG_ASSERTIONS`,
  `CO_AWAKE_LOG_AWAKE`, `CO_AWAKE_LOG_ANIMATION`,
  `CO_AWAKE_FORCE_THERMAL`, and
  `CO_AWAKE_LOG_THERMAL`.
- **Built-in preset keywords** and the `gifs/presets.json` manifest schema.
- **Observable behavior** — the status menu structure, the default preset, and the load-adaptive
  speed contract.

Internal implementation details (Swift types, `Tuning` constants, file structure) are **not** part
of the public API and may change in any release.

## [Unreleased]

## [4.3.0] - 2026-12-17

### Added
- **Allow Display Sleep (`R41`):** opt-in `Keep Awake For ▸ Allow Display Sleep`, CLI `--allow-display-sleep on|off`, and `CO_AWAKE_ALLOW_DISPLAY_SLEEP` switch Keep Awake from `caffeinate -di` (default) to `caffeinate -i` so the display can sleep while the Mac stays awake. Toggling while active respawns the child; persisted in `state.json` (`settings.allowDisplaySleep`).
- **Signal-only `awake toggle` (`R42`):** sends `SIGUSR1` to the resident instance (oldest match started before the caller) to flip Keep Awake through the same `toggleKeepAwakeQuick()` path as Option-click and the first menu row, replying `{"action":"toggled","pid":N}` (exit 1 with empty stdout when not running or given companion arguments).
- **Pause in Low Power Mode (`R43`):** opt-in `Keep Awake For ▸ Pause in Low Power Mode` (persisted in `state.json` as `settings.pauseKeepAwakeInLowPowerMode`) pauses Keep Awake while macOS Low Power Mode is active and auto-resumes when it turns off; overridable by an explicit user arm gesture, while thermal and the 5% battery floor remain non-overridable.
- **Keep Awake with External Display (`R44`):** opt-in `Keep Awake For ▸ Keep Awake with External Display` (persisted in `state.json` as `settings.keepAwakeOnExternalDisplay`) uses `CGGetOnlineDisplayList` (handling both extended and hardware-mirrored external displays) to auto-arm Keep Awake on connect and release on disconnect without cancelling manually armed holds.

## [4.2.0] - 2026-12-17

**Semver exception (Master ruling 2026-12-17):** the install layout and the `status` exit codes change, which the rule above makes MAJOR; this ships as a MINOR by explicit decision.

### Changed
- The compiled binary lives in the gitignored `build/` (`build/CoAwake`), not beside the source. `awake build` deletes a root `CoAwake` left by an older install.
- `status` exits 1 with a stderr line and no JSON when the process table cannot be read, instead of reporting `{"running":false}`.

### Upgrade
- Re-run `install.sh --login` (or toggle Start at Login off and on). An in-app update from 4.1.2 or earlier builds into `build/` and deletes the old root binary, so its Restart fails to bring the app back until the login item is re-registered.

## [4.1.2] - 2026-12-17

### Fixed
- `status` no longer reports the previous instance's Keep Awake intent after a restart (an indefinite hold read `active:true` with no hold running). A launch writes the state file once it has resolved what it restored.

## [4.1.1] - 2026-12-17

### Changed
- A timed Keep Awake window ends at its deadline even while paused (low battery or thermal pressure). Previously, within one run, it stayed on (`Stop Keep Awake · paused`) until the pause cleared and then ended about a second later.

### Fixed
- `start` exits 1 when the process table cannot be read, instead of treating it as "nobody running" and possibly starting a second instance.

## [4.1.0] - 2026-12-17

Forwarding removal. **Semver exception (Master ruling 2026-12-15):** this changes the Public API `start` reply and exit codes, which the rule above makes MAJOR; it ships as a MINOR by explicit decision. Later releases follow the rule.

### Removed
- Runtime intent forwarding: `start` with an instance already running no longer applies its settings to it. The `forwarded` and `unchanged` replies, the `intents/` spool beside `state.json`, the `SIGUSR1` handling, the launcher-to-binary `CO_AWAKE_FORWARD_ONLY` protocol and its private exit 3 are gone.

### Changed
- `start` beside a running instance (launcher or binary, with or without flags) exits 1 with one stderr line naming its pid and changes nothing. Change a running instance from its menu, or quit and restart it with flags.
- A second login-item start beside a running instance exits 1 instead of replying `unchanged`.

## [4.0.0] - 2026-12-15

Simplification release: features, flags and compatibility bridges with little decision value are removed.

### Removed
- CLI flags `--speed-multiplier`, `--show-all-sources` and `--extra`. Auto speed is the only speed.
- Environment variables `CO_AWAKE_UPDATE_CHECK`, `CO_AWAKE_SHOW_ALL` and `CO_AWAKE_LOG_BATTERY_DIAGNOSTICS` (`snapshot` `battery_health_pct` / `battery_cycles` carry that reading). `CO_AWAKE_BIN_NAME` is launcher-to-binary plumbing, no longer Public API.
- Compatibility shims: retired spellings (`set`, `--once`, `--status`, `--precompile`, `--label`, `--no-detach`, `--detach`) and `CO_AWARENESS_*` names now get the generic unknown-command / unknown-flag error; saved `labelMode` is no longer decoded; the `menubar-load-runner` state-directory migration is gone.
- The interpreted `swift` fallback: a failed build exits 1 and launches nothing.
- Menu: Indicator Bar Tint (the track line on colored art is a fixed Dusty Teal; `state.json` drops `keepAwake.tint`) and both `Custom…` prompts (CLI windows and thresholds still work).
- Telemetry: the ANE source (`--load-source ane`, `ane_w`) and the GPU Renderer/Tiler split (`gpu_rend_pct`, `gpu_tiler_pct`).
- Login item arguments: `scripts/install-login-item.sh` takes none and refuses any; the login item runs a bare `CoAwake start` and restores settings from `state.json`. An indefinite Keep Awake is no longer re-armed at login (an unexpired timed window still resumes).
- `install.sh` no longer prompts for start-at-login or prints a `kickstart` hint; `--login` alone registers the login item.
- `tests/menu-dump.applescript` and `tests/install-smoke.sh`.

### Changed
- `snapshot` `v` is `2`.
- A bad `--display` warns and degrades to `gif` at launch, like `CO_AWAKE_DISPLAY`; a forward stays strict (exit 1).
- `start` forwards only to the oldest instance that started before the caller, so a booting instance never adopts a younger transient process; an unreadable own start time exits 1.
- A failed login-item `bootstrap` removes the plist instead of leaving it to start the app at the next login.

### Upgrade
- A pre-4.0 login item whose plist baked a removed flag fails at start after an in-app update (`kickstart` replays the old argv). Re-run `install.sh --login`, or toggle Start at Login off and on.

## [3.3.3] - 2026-12-12

### Changed
- Other sleep-assertion holders are reported in real time: the list is the latest sample, with no 8 s retention. The track line and the holder rows clear on the first 2 s tick after a holder releases, and are re-read immediately when the menu opens and right after Keep Awake is turned on or off, so turning Off shows a foreign hold (or its absence) at once. Our own `caffeinate` is excluded by `AssertionOnBehalfOfPID` as well as its pid, so a dying child is never listed as foreign. A renewal loop whose gap a tick lands in reads as not holding for that tick.

### Fixed
- `start` no longer forwards to an instance launched with `--extra`, which never applies forwarded settings; it previously replied `forwarded` while the request was silently dropped. With only `--extra` instances running, `start` now launches a resident instance.

## [3.3.2] - 2026-12-09

### Fixed
- The launcher names the replacement when it refuses a retired `CO_AWARENESS_*` variable even before a binary is built (a fresh checkout or worktree), reading the hint from the binary's own retired-variable table; previously it named only the retired variable, and `tests/qa.sh --core` was red there.

### Changed
- `publish-cover` builds and audits the cover bundle automatically but deploys only after the owner confirms that deploy; the cover page is `docs/media/cover.html`, and the build script no longer falls back silently between two paths.

## [3.3.1] - 2026-12-05

### Fixed
- Removed the ineffective `NSColor.labelColor` `attributedTitle` override on the disabled sleep-assertion menu rows (`machineAwakeItem` and foreign holder rows) and its `setOtherAssertionRowTitle` helper; AppKit dims disabled `NSMenuItem`s regardless of `NSColor.labelColor`. Kept monospaced digits on `machineAwakeItem` for countdown stability, and synced `docs/ARCHITECTURE.md` and `docs/media/cover.html` to actual disabled-row rendering.

## [3.3.0] - 2026-12-03

### Changed
- **Top-level uncapped sleep-assertion rows in full label color.**
  - Promoted the machine sleep-hold summary row (`Mac held awake — …` / `Idle sleep held…` / `Nothing holding sleep`) and all indented foreign assertion rows directly under `Keep Awake For ▸` in the root menu, removing the 4-row cap (`assertionRowCap`) and the `…and N more` overflow row.
  - Ordered holder rows display-holders first then alphabetical (matching the machine-state row's attribution), and rendered both the summary and holder rows in full `NSColor.labelColor` while keeping them non-interactive.
  - `Battery Release Threshold ▸` is now the last row of `Keep Awake For ▸`.
- **Middle-split bottom track line for non-own holds.**
  - Across all three display modes (`Runner GIF`, `Trace Chart`, `Live Value`), our own active Keep Awake hold continues to draw a solid horizontal track line (`bar=solid`), while foreign display holds (`45%` alpha) and armed-but-paused holds (`22%` alpha) draw two equal segments separated by a centered `3.0 pt` break (`bar=split`).
  - Added `bar=solid|split|none` to `CO_AWAKE_LOG_AWAKE=1` output and covered it in `tests/qa.sh` §3e.

## [3.2.3] - 2026-12-02

### Fixed
- Login item: `install-login-item.sh` and `uninstall-login-item.sh` fail loudly instead of reading a `launchctl` failure as "no job"; a failed install restores the previous plist (or keeps the new one when the old job had no plist on disk), and a failed restore says so and keeps the backup.
- `uninstall.sh` removes a job launchd still holds even when its plist is gone, works without a GUI domain (ssh), and stops before deleting the checkout if login-item removal fails.
- `awake build` rebuilds a binary whose code signature is missing, mis-identified or invalid, and a failed `codesign` fails the build.
- Start at Login reflects what launchd actually has loaded; a failed toggle shows the script's error.

## [3.2.2] - 2026-11-10

### Changed

- **Flatten `Settings` into the top-level menu; nest presets under `Runner GIF ▸`.**
  - Removed the `Settings ▸` wrapper row and promoted `Start at Login` and `Check for Updates…` (or `Update to vX.Y.Z…`) directly to the top-level menu.
  - Collapsed `Display Mode` into a top-level 3-option radio group (`Runner GIF ▸`, `Trace Chart`, `Live Value`), with the 10 GIF presets directly nested as the submenu of `Runner GIF ▸`.

## [3.2.1] - 2026-11-10

### Changed

- **Remove `Diagnostics` root menu entry; move sleep assertions into `Keep Awake For ▸` and hardware splits to row tooltips.**
  - Relocated the machine sleep-hold status row and indented foreign assertion rows directly into `Keep Awake For ▸`.
  - Moved secondary per-source splits (`CPU` P/E cores, `GPU` Renderer/Tiler, `Memory` swap, `Fan` per-fan RPM, `Temperature` sensor spread) onto the hover `toolTip` of each corresponding row in the root menu, eliminating the `Diagnostics` submenu.

## [3.2.0] - 2026-11-10

### Changed

- **Auto-match Keep Awake bar tint to monochrome themes; scope `Indicator Bar Tint` to colored GIFs.**
  - In monochrome display states (`Trace Chart`, `Live Value`, Reduce Motion handoff, and monochrome `*-white` / `*-black` GIF presets), the Keep Awake bottom bar automatically uses the appearance-matched monochrome tone (`traceChartMonoDark` / `traceChartMonoLight`) across all three hold levels (own / foreign / paused), and `Settings ▸ Indicator Bar Tint` is hidden.
  - When a full-color GIF preset (`Chihiro`, `Totoro`, or custom colored `.gif`) is active in `Runner GIF` mode, `Settings ▸ Indicator Bar Tint` is shown and applies the selected palette hue.
- **Streamline `Diagnostics` submenu (KISS deduplication).**
  - Hide `Animation Speed` and its separator whenever `Runner GIF` is not actively animating (`Trace Chart`, `Live Value`, or paused under Reduce Motion where the root menu already surfaces the handoff).
  - Remove the redundant `Other Assertions` header and `none` placeholder row; format active foreign assertions concisely as `<owner> (display / idle ×N)` instead of repeating raw IOKit type strings on every row.
  - Hide the `Fan` split row when all fans are at `0 RPM` or on single-fan machines (already shown on the root `Fan:` row), and format multi-fan active readings as `Fan: #1 … · #2 …`; drop the stale `P-cores` prefix from `Temperature` and omit the range when all sensors round to the same temperature as the root row.

## [3.1.14] - 2026-11-10

### Fixed

- **Increase Keep Awake bottom bar thickness to 2.0pt with symmetric 19.0pt canvas (`labelChartImageHeight = 19.0`).**
  Updated `Tuning.keepAwakeBarThickness` from `1.5` to `2.0` and aligned `Tuning.labelChartImageHeight`
  from `18.5` to `19.0` (`1pt + 2pt + 1pt + 14pt + 1pt = 19pt`), preserving 1pt top/bottom margins and
  strict Retina 2x pixel alignment without altering other layout settings.

## [3.1.13] - 2026-11-08

### Fixed

- **Align CPU/bandwidth baseline priming, M4 die-temperature sensors, and GPU residency with live system load.**
  - `CPULoadMonitor` and `BandwidthLoadMonitor` now honor `elapsed == nil` baseline priming (`primeInactiveSources()`, `setLoadSource()`, launch), resetting tick and `IOReport` baselines instead of differencing across dormant gaps when switching sources or opening the menu.
  - `TemperatureLoadMonitor` now scans both `Tp*` (P-core) and `Te*` (E-core) SMC sensor families and selects even-indexed live cluster sensors (`Tpx0/2/4/8/A/C`, `Tex0/2`) on M4+, excluding odd-indexed peak-hold registers (`Tpx1/3/5/9/B/D`, `Tex1/3`) that stayed pinned at 75–84 °C at idle.
  - `GPULoadMonitor` now measures active GPU residency over the sampling window via `IOReport` (`GPU Stats` / `GPU Performance States` / `GPUPH`), retaining `IOAccelerator` for the `Renderer`/`Tiler` pipeline split and hardware fallback.

## [3.1.12] - 2026-11-08

### Fixed

- **Symmetric vertical centering for 1.5pt Keep Awake bar + 1.0pt gap (`labelChartImageHeight = 18.5`).**
  Aligned the `.trace` and `.value` canvas height with the 1.5pt underline + 1.0pt gap + 14pt content
  band (`1pt + 1.5pt + 1pt + 14pt + 1pt = 18.5pt`) so top and bottom status-bar margins match.

## [3.1.11] - 2026-11-08

### Fixed

- **UI Refinement**: Adjusted Keep Awake bar thickness to 1.5pt and vertical gap to 1pt for a more refined visual balance.

## [3.1.10] - 2026-11-08

### Fixed

- **Surface explicit Reduce Motion handoff status in the menu.** When macOS Reduce Motion is on and
  `Runner GIF` is selected, the root menu now displays `↳ GIF paused — Reduce Motion is on (showing Live Value)`
  and annotates `Settings ▸ Display Mode ▸ Runner GIF`, `Diagnostics ▸ Animation Speed`, and `About`
  so the automatic handoff to `Live Value` is never silent.

## [3.1.9] - 2026-11-08

### Fixed

- **Compact UI**: Reduced Keep Awake bar thickness and vertical gap to 1pt each, increasing the vertical headroom for GIF/Trace/Value content while maintaining clear visual separation.

## [3.1.8] - 2026-11-08

### Fixed

- **Keep Awake vertical layering & zero-jitter stability across all three display modes (`.gif`, `.trace`, `.value`).**
  Fixed the `.trace` 14pt bar band (`labelChartImageHeight = 20`) above the 2pt underline + 2pt gap
  so `quantizedTraceBarHeight` preserves full `[2.5, 14.0]` pt dynamics without squashing low-load
  bars; pinned `gifLayer.frame` and `contentsScale` across `updateDisplaySlot()` and
  `updateKeepAwakeBar()` so toggling Keep Awake never jumps the GIF vertically; added
  `ValueRenderSignature` caching and `lastValueDisplayText` reporting to `.value` mode so steady-state
  ticks skip redundant `NSImage` rebuilds and `CO_AWAKE_LOG_SLOTS` reports the live readout.

## [3.1.7] - 2026-11-07
### Fixed
- **Visual Separation**: Keep Awake bar in GIF/Trace/Value display modes now includes a 2pt gap from the content, preventing overlap and improving readability.
- **Rendering**: Fixed potential subview clipping issues on macOS 15+ status item buttons by unifying Keep Awake UI layering.

## [3.1.6] - 2026-11-05

### Fixed

- **Refreshed About dialog and cover page (`awake.binlecode.com`) to match current single-slot architecture and v3.1 telemetry.**
  Updated `AppInfo.tagline` and `showAbout()` to report the active display mode (`Runner GIF`,
  `Trace Chart`, or `Live Value`), live source reading, Keep Awake hold state, and a direct `Website`
  button (`https://awake.binlecode.com`); updated `docs/media/cover.html` interactive demos and copy
  to show the 10-source 4-tier menu, monochrome trace-chart pill bars, single-slot inline countdown,
  and `CO_AWAKE_DISPLAY`.

## [3.1.5] - 2026-11-05

### Fixed

- **Aligned trace-chart bar heights and GIF animation speed 1:1 with live reader values.**
  Removed artificial baseline subtractions (`memoryIdleFloor = 0.55`, `temperatureFloorCelsius = 30`),
  `cpuSmoothingAlpha = 0.2` EMA lag, `speedUpdateHysteresis = 0.08` deadband, and memory-pressure
  reverse speed throttling; unified Battery on `currentChargeFraction` and Fan on the most utilized
  fan; mapped trace-chart bars linearly across `[labelChartBarWidth, labelChartHeight]` (`[2.6pt, 14.0pt]`)
  to eliminate the `0%–18.6%` minimum-dot dead zone; and replaced stateful `ThroughputScaler` with
  stateless logarithmic scaling (`Tuning.logScale`) for unbounded rate sources (network, disk, ANE,
  DRAM bus bandwidth).

## [3.1.4] - 2026-10-29

### Fixed

- **Eliminated steady-state `.trace` redraws and closed-menu `NSMenuItem` churn on the 2 s tick.**
  In `.trace` mode, `updateDisplaySlot()` previously assigned a new `NSImage` on every 2 s tick even
  when all 12 quantized bar heights, appearance, tint, and countdown text were unchanged, triggering
  AppKit layout passes, `CA::Transaction` backing-store allocations (+13 page faults/tick), and
  `NSStatusItem` replicant snapshots (~0.5% CPU). `TraceRenderSignature` now skips `button.image`
  replacement when the rendered state is unchanged, `sampleSystemLoad()` gates
  `refreshKeepAwakeSelectionState()` on `isMenuOpen`, `statusItemAccessibilityLabel` deduplicates
  VoiceOver label updates (preserving R22 battery diagnostics in `.gif`/`.trace`), and unused
  `getloadavg` polling (`cachedLoadAverages`) is removed — dropping steady-state `.trace` load to
  0.0% CPU (<1 ms per 2 s tick).
- **Login-item LaunchAgent supervises the ad-hoc signed `CoAwake` Mach-O binary directly.**
  `scripts/install-login-item.sh` and `awake build` now stamp `CoAwake` with identifier
  `com.binle.coawake` (`codesign -fs - -i com.binle.coawake`), supervise `CoAwake start` directly
  without a redundant post-`bootstrap` `kickstart -k` race, and log detached/login-item output to
  `~/Library/Logs/co-awake.log`.

## [3.1.3] - 2026-10-27

### Fixed

- **Apple Silicon `battery_health_pct` and mAh capacity diagnostics no longer hardcode `100%`.**
  On Apple Silicon Macs, top-level `AppleSmartBattery` `MaxCapacity` is always `100` (the 0–100%
  state-of-charge denominator for `CurrentCapacity`), while real mAh capacities (`FullChargeCapacity`,
  `NominalChargeCapacity`, `DesignCapacity`) live inside the nested `BatteryData` dictionary.
  `BatteryDiagnosticsReader` now reads `BatteryData` mAh capacities first and computes real health
  percentage (`FullChargeCapacity / DesignCapacity`, e.g. `85.9%` on a 360-cycle M1 Air instead of
  `100.0%`).

## [3.1.2] - 2026-10-27

### Changed

- **Single-sourced version in `VERSION`.** `AppInfo.version` reads the root `VERSION` file at
  startup and `build-cover-dist.sh` injects it into the cover bundle, eliminating manual version
  duplication across `CoAwake.swift`, `README.md`, `docs/ARCHITECTURE.md`, and `docs/media/cover.html`.

## [3.1.1] - 2026-10-27

### Fixed

- **M1–M3 die temperature discovery no longer picks synthetic trip-offset keys (`Tp*z`).** On chips
  without `Tpx*` cluster-maximum keys (e.g. M1 `MacBookAir10,1`), `TemperatureLoadMonitor` fell back
  to the full 28-key `Tp**` family, whose `Tp<N>z` entries carry a fixed +12…+17 °C offset above the
  core sensor (`Tp<N>a`). Discovery now prefers `Tpx*` (M4+), then `Tp*a` (M1–M3 per-core sensors),
  and excludes `*z`/`*b` offset keys on the final fallback.
- **Detached `animationView` and `countdownLabel` from `NSStatusBarButton` in `.trace` and `.value`
  modes.** Keeping hidden layer-backed subviews attached inside `statusItem.button.subviews` caused
  AppKit's `NSStatusItem` replicant snapshotter (`_updateReplicantsUnlessMenuIsTracking:`) to re-dirty
  the button backing layer on every pass after a Screen Sharing or multi-display session, spinning
  ~30% CPU until relaunch.

## [3.1.0] - 2026-10-18

### Changed

- **Menu restructured around "glance at the values, act in one click".** The root menu holds only
  primary readings and the actions you use daily; splits and rarely changed settings move one level down.
  - **One click picks the driving source.** The ten telemetry rows are now a radio group: click a reading
    to make it drive the animation, and the dot marks the active one. `Selected Metric ▸` is gone, so
    each action has one entry point. Clicking a *different* row clears the ~24 s Trace history (sources
    have different units and their histories can't be combined) and saves the new source. Clicking the row that is
    already selected does nothing. Each root row shows one primary value; the `[Active · 1.25x]`
    suffix is gone.
  - **The Keep Awake toggle is the first row.** `Start Keep Awake`, or
    `Stop Keep Awake · 29:58 left · paused` built from three independent parts: on/off, when it stops (indefinite, timed, or
    `until <process> exits`), and whether the hold is active or paused. A click runs the same path as
    ⌥-click, so the 5% floor and the low-battery override gesture are unchanged.
  - **`Keep Awake For ▸`** lists the durations (30 min … 8 h, then `Until turned off`,
    `Until a process exits…`, `Custom…`), the countdown status row, and `Battery Release Threshold ▸`
    (formerly `Battery Safety Floor`). Its parent row shows the current value or `Never`. The `Off` row is
    gone; turning Keep Awake off is done from the first row.
  - **`Diagnostics ▸`** collects the sleep-assertion view (This Mac / Other Assertions), the hardware
    splits (CPU P/E, GPU Renderer/Tiler, swap, per-sensor temperature, per-fan, battery current and
    health) and the `Animation Speed` multiplier. A split row is shown only when its reader's own
    validity flags hold (inheriting the reader's existing validity semantics and limitations).
  - **`Settings ▸`** collects Display Mode, Runner Preset (visible in every display mode; picking one
    switches back to the GIF), Indicator Bar Tint, Start at Login, and a single update row
    (`Check for Updates…` / `Checking for Updates…` / `Update to vX.Y.Z…` / `Building vX.Y.Z…`). When a
    newer tag is known, the root row reads `Settings · Update available`.

### Removed

- **`dog-white` and `dog-black` presets** (and their GIFs). `awake presets` now lists 10, and no
  compatibility alias is provided.
  - **Cold start is lenient.** A saved state or LaunchAgent that still says `--preset dog-*` falls back to the
    default preset `horse-white` with a stderr warning. The app still launches, and the next save
    overwrites the stale key.
  - **Forwarding is strict.** `awake --preset dog-black` sent to a running instance **exits 1** and
    points to `awake presets`. The running instance keeps its preset.
  - An explicit path to a deleted GIF (`--preset gifs/running-dog-black.gif`) is not downgraded. It
    reports `GIF file not found`, under the existing bad-GIF contract.

### Fixed

- **`snapshot` no longer reports a reassuring default it did not read.** A refused
  `kern.memorystatus_vm_pressure_level` read (e.g. `EPERM` in a sandbox) printed
  `"memory_pressure":"normal"`; it now omits the key, as it does for a value outside the kernel's
  1/2/4 levels. `power_source` printed `"ac"` whenever the battery reader was unavailable; it is now
  taken from explicit IOPS power-source descriptions and omitted when IOPS gives no answer, the supply is a
  UPS, or no explicit battery description exists. `temp_c` printed the 30 °C scale
  floor when every die cluster was parked; it is now absent there. `thermal` is absent for a level
  this build cannot name instead of falling back to `"nominal"`. The menu is unchanged.

### Documentation

- **Honest telemetry contract** (`docs/ARCHITECTURE.md` § 4.7): an absent key means unknown, and
  the caller owns that decision. Unattended agent jobs hold the machine awake with
  `caffeinate -i -w <pid>`, not Keep Awake.
- **User manual** (`docs/RUNBOOK-user-manual.md`, new): how people and agents use co-awake — a mental model
  of the two tracks (menu bar for people, `snapshot` / `status` for programs), five scenarios ranked
  by value (pre-inference bus and memory check, heat and fan diagnosis, unattended sleep holds,
  appearance, battery health), a menu map with every Keep Awake state, how to read absent keys, a
  CLI cheat sheet, and an FAQ. Registered as a document kind in `docs/ARCHITECTURE.md` § 0 and
  `AGENTS.md`.
- **README restructured** around the two tracks and routing to the manual and the architecture. The
  long menu and Keep Awake walkthrough moved to the manual; stale descriptions of menu rows that no
  longer exist (load averages, width, the in-menu history graph) and of `--keep-awake` being refused
  by a running instance are gone.

## [3.0.0] - 2026-10-12

### Changed - Breaking
- **Rename to `co-awake` and command `awake`**: The repository, application, and ecosystem member name is now `co-awake`. The CLI command is `awake` (replacing `co-awareness`, retiring `coa`).
- **Environment variables**: All environment variables and QA/debug hooks use the `CO_AWAKE_*` prefix (e.g. `CO_AWAKE_PRESET`, `CO_AWAKE_DISPLAY`, `CO_AWAKE_KEEP_AWAKE`). Any non-empty `CO_AWARENESS_*` variable is refused with exit code 1 naming its replacement.
- **LaunchAgent label**: Login item label is `com.binle.coawake` (replaces `ai.bera.coawareness`).
- **State directory**: Migrated to `~/Library/Application Support/co-awake` with chained migration supporting legacy `co-awareness` and `menubar-load-runner`.
- **`--extra` state isolation and lifecycle defense**: An instance launched with `--extra` is strictly read-only with respect to `state.json` (skipping `persistState()`, legacy directory migration, and intent queue consumption), defending the single-writer invariant against concurrent instances. It preserves `--extra` across in-app restarts.

### Upgrade Notes
- **Do not upgrade via menu Update**: Because the launcher filename changes across the major release, updating from the v2.4.x menu will break the running instance. Instead, reinstall using:
  ```bash
  ~/.local/share/co-awareness/uninstall.sh --yes
  curl -fsSL https://raw.githubusercontent.com/binlecode/co-awake/main/install.sh | bash
  ```

## [2.4.2] - 2026-10-06

### Changed

- **Monochrome status bar trace sparkline.** The status bar trace chart (`--display trace`)
  now renders in calibrated monochrome adaptive to Dark and Light appearances, replacing the
  multi-color mineral palette for a cleaner, native menu bar look while keeping full sparkline
  height dynamics and clear separation from Keep Awake indicator tints.
- **Ergonomic driver submenu label.** Renamed the `Driving Telemetry Source ▸` submenu item to
  `Selected Metric ▸`, replacing internal/academic telemetry jargon with standard, intuitive
  metric selection terminology.

## [2.4.1] - 2026-09-30

### Removed

- **The legacy-argv bridge.** The launcher no longer reads the argv that builds before 2.4.0 emit on
  their own (the updater's `--precompile`, its Restart command, a login item's `--no-detach <preset>`),
  and the app no longer rewrites a login item in that form. Every retired spelling is now refused with
  its replacement. An install still on 2.3.x or earlier should re-run `install.sh` (and
  `scripts/install-login-item.sh` if login start was on) instead of updating from the menu.

## [2.4.0] - 2026-09-30

### Changed

- **One CLI grammar for agents and humans.** The first argument is a command — `start` (the
  default), `status`, `snapshot`, `presets`, `build` — and every setting is a named flag. The preset
  moves from the first argument to `--preset <key|path>` (env `CO_AWAKE_PRESET`).
- **`start` is idempotent.** With an instance already running, the settings (`--preset`,
  `--display`, `--load-source`, `--keep-awake`, `--keep-awake-pid`, `--battery-threshold`) are
  validated and applied to it live, and the command replies `{"action":"forwarded","pid":N}`; with
  none it replies `unchanged` and exits 0 instead of "already running" / exit 1. Launch-only flags
  (`--speed-multiplier`, `--show-all-sources`, `--no-update-check`, `--foreground`) are refused while
  an instance runs, and nothing in that call is applied. A detached start replies
  `{"action":"started","pid":N,"log":"…"}`.
- **One help text**, generated by the binary; the launcher no longer keeps its own copy, and the
  help lists no presets — `co-awareness presets` does, from `gifs/presets.json`.

### Added

- **`presets` command**: one JSON line with the default and every built-in preset's key and title.

### Removed

- `set` / `--set` (use `start`, or the flags on their own), `--once` (`snapshot`), `--status`
  (`status`), `--precompile` (`build`), `--label` (`--display`), `--no-detach` (`--foreground`),
  `--detach` (the default), the positional preset (`--preset`), and the env variables
  `CO_AWAKE_PATH` (`CO_AWAKE_PRESET`) and `CO_AWAKE_LABEL` (`CO_AWAKE_DISPLAY`).
  Each is refused with exit 1 and a pointer to its replacement. The argv that earlier builds emit on
  their own — the updater's `--precompile`, its Restart command, and a login item's
  `--no-detach <preset>` — is still read by the launcher for now, and a login item in that form is
  rewritten to the new one on first launch.

### Fixed

- **Concurrent forwards no longer overwrite each other.** Each forward is its own file in an
  `intents/` spool next to `state.json`, taken by rename before it is read, so back-to-back
  forwards all land; the single `intent.json` lost fields when two arrived together.
- **A forward to an instance that is still starting no longer kills it** (`SIGUSR1`'s default
  action); it is applied once the instance is listening.
- **Forwarded values are validated before sending.** An invalid display, source, window, pid,
  threshold or preset used to be dropped silently by the running instance; it is now refused with
  exit 1 and nothing is sent.

## [2.3.2] - 2026-09-29

### Fixed

- **Keep Awake menu selection exclusivity**: Fixed a contradiction in Section 1 (Controls & Duration) of the Keep Awake submenu where "Off" and "Until turned off" were both checked when sleep prevention was disabled. Duration and target rows are now only marked when Keep Awake is enabled, establishing strict mutual exclusion across the entire section.

## [2.3.1] - 2026-09-29

### Fixed

- **Keep Awake off layout collapse**: Fixed an issue where switching from windowed Keep Awake (with countdown displayed) back to Keep Awake off caused the entire status item (both GIF and countdown) to disappear. The GIF host view's legacy `autoresizingMask = [.width, .height]` has been cleared to `[]`, strictly confining internal layout ownership to `updateDisplaySlot()` and preventing AppKit's asynchronous button width reduction from collapsing the GIF view to zero width.
- **GIF frame rasterization decoupling**: `updateRenderedFrames` now sizes available rasterization width strictly against `slotLength()` instead of composite `statusItem.length`, ensuring character art rasterization remains invariant to the presence or absence of the countdown label.
- **Status bar button height fallback**: `updateDisplaySlot()` now guards against transient zero-height button bounds at early launch by falling back to `NSStatusBar.system.thickness`.

## [2.3.0] - 2026-09-29

### Added

- **Runtime intent forwarding (`set`)**: Added `set` subcommand (`co-awareness set [--keep-awake <dur>] [--keep-awake-pid <pid>] [--battery-threshold <pct>] [--display <mode>] [--load-source <src>] [preset]`). Forwards runtime intent to the active resident instance via atomic `intent.json` and POSIX `SIGUSR1`, eliminating singleton collision errors when controlling a running menu bar instance.
- **Enriched `--once` snapshot**: Added `power_source` ("ac" | "battery"), `memory_pressure` ("normal" | "warn" | "critical"), `cpu_p_cores`, `cpu_e_cores`, `battery_health_pct`, and `battery_cycles` to the single-line telemetry JSON contract.
- **State storage symmetry**: Extended `state.json` to persist `loadSource` and `preset`, maintaining consistency between CLI flags and GUI selections across relaunches.
- **Orthogonal appearance and driver submenus**: Decoupled `Display Mode ▸` (Runner GIF, Trace Chart, Live Value), `Runner Preset ▸` (character skins), and `Driving Telemetry Source ▸` (explicit 10-source selector).

### Changed

- **Read-only telemetry dashboard**: Top 10 hardware sensor items are now non-interactive readouts with inline active driver tags (`[Active · <x>x]`), preventing accidental driver switching during inspection.
- **Nested Keep Awake preferences**: Reorganized `Keep Awake ▸` with duration controls at the top, `Battery Safety Floor` and `Indicator Bar Tint` nested within, and system assertions grouped below.
- **Noise reduction**: Removed internal layout debug rows `Width: 18 pt` and `Load Avg: -- / -- / --`.

## [2.2.1] - 2026-09-28

### Changed

- **Menu structure simplification**: eliminated the intermediate `Settings ▸` submenu wrapper.
  `Battery Threshold` is now a standalone root-level submenu with nested value selection, and
  `Start at Login` is a direct root-level toggle.

### Removed

- **Manual Freeze Animation**: removed the manual `Freeze Animation` menu toggle and its
  `state.json` persistence (`settings.freezeAnimation`). System Reduce Motion accessibility
  continues to be honored live.

## [2.2.0] - 2026-09-27

### Added

- **Unified telemetry source list**: The top metrics section and the collapsible "Other Sources" list
  are merged into a single flat source list at the top of the menu (`CPU`, `Memory`, `DRAM Bandwidth`,
  `GPU`, `Network`, `Disk`, `Fan`, `Battery`, `Temperature`, `ANE`). Each available source displays its
  live readout directly. Clicking any row immediately switches the active telemetry monitor driving the
  status bar item.
- **Trace Chart and Live Value at the top of Presets**: The `Presets ▸` submenu now features
  `Trace Chart` and `Live Value` at the top above the GIF presets. Selecting `Trace Chart` or `Live Value`
  switches the status bar representation directly, while selecting any GIF switches to that animated runner.
  Mutually exclusive selection checkmarks indicate the active representation.
- **Single status bar display architecture (`--display`)**: The status bar representation is configured
  via `--display <gif|trace|value|chart>` or `CO_AWAKE_DISPLAY`, unifying all visual forms into one
  slot with zero jitter.

## [2.1.0] - 2026-09-26

### Added

- **`--label chart`: the last 60 seconds, on the menu bar.** The label slot could show a number or
  a fixed tag, but a single reading can't tell you whether a spike is just starting or already over,
  and the dropdown's sparkline only showed that after a click. A new label mode, **Trace Chart**
  (`--label chart`, `CO_AWAKE_LABEL=chart`, or Settings ▸ Menu Bar Label), draws the active
  source's load history as a 45 pt bar sparkline in the adjacent slot. It uses the same
  green/amber/red thresholds as the dropdown (inverted for battery) and redraws on the same 2 s tick.
  The slot keeps a fixed width, so nothing beside it moves; a Keep Awake countdown sits next to the
  chart, closest to the icon, in the Keep Awake tint. Remembered across relaunches like the other modes.
  `chart` is now a reserved keyword, so a custom label reading literally "chart" can't be expressed.

## [2.0.1] - 2026-09-22

### Changed

- **Internal restructuring, no behavior change.** The app's main class sheds what never needed its
  state (GIF decoding, submenu construction) and its copy-pasted per-source branches: the dropdown's
  readout, state and VoiceOver lines now come from one path, and the menu-bar label's text and the
  width it reserves come from one builder, so the two can no longer drift apart. Every menu row,
  VoiceOver label and label width was compared before and after for all ten sources and is unchanged.

## [2.0.0] - 2026-09-22

### Added

- **`--once`: the sensors, as one line of JSON, for anything that isn't a pair of eyes.** The nine
  unprivileged readers used to run only behind a status item that had to be on screen, so nothing
  else on the machine — a script, a status line, an agent about to start a 40-minute build — could
  ask what the hardware was doing. `./co-awareness --once` prints every reading this Mac
  answers for in physical units and exits: `{"v":1,"cpu_pct":14.2,…,"temp_c":78.0,"thermal":"nominal"}`.
  No menu bar, no `state.json`, no compile, nothing held — safe beside a running instance and safe in
  parallel with itself. A source this machine can't read is an **absent key**, never a `null` and
  never a `0` standing in for "no reading"; `v` is the schema version and is always present. It must
  be the only argument, since every other flag configures a GUI this path never builds. Takes about
  0.3 s: the throughput readers are counter deltas, so it samples, waits, and samples again. (R24)
- **`--status`: is one already running, and is it holding the Mac awake?** `--once` answers for the
  machine and structurally cannot answer for the app — a snapshot is stateless and knows no other
  process — so a script or an agent had no way to ask whether an instance was already resident, or
  whether a Keep Awake window was still open and for how much longer. `./co-awareness --status`
  prints one line and exits: `{"running":false}`, or
  `{"running":true,"pid":1598,"keep_awake":{"active":true,"remaining_s":3540}}`. Read-only in both
  directions — it probes the process table and reads `state.json`, and writes neither. **Exit 0
  whether or not an instance is up**: nothing resident is an answer, not a failure, and exit 1 is
  reserved for not having answered at all. A hold with no end time (indefinite, or bound to a pid)
  reports `active` with `remaining_s` **absent**, never a `0`; and with no instance up there is no
  `keep_awake` key at all, since the saved intent outlives the process that wrote it and would
  otherwise report a hold nothing is holding. Must be the only argument. (R27)
- **`--load-source bandwidth`: the DRAM bus, the ceiling a local model actually hits.** The memory
  reader measures capacity and paging; during inference the limit is the bus, and a Mac can sit at
  40% RAM with the bus saturated — nothing in the app could show it. The reading comes from the
  memory controller's own residency histogram, so it is a true GB/s rate rather than a derived one.
  Measured on an M4 Max: 16 GB/s idle, 46–78 under ordinary desktop work, 335 under eight threads
  streaming buffers far larger than cache. Menu bar reads `BW 185.2 GB/s`, menu row `Memory Bandwidth: 185.2 GB/s`, snapshot
  `bw_gbps`. (R25)
- **The CPU row now says which half of the chip is busy** — `CPU (smoothed): 35.2% · P 12% · E 78%`.
  Four saturated E-cores and four saturated P-cores both read 35% on the row above, and they are
  different machine states with different thermal futures. Costs no new syscall: it is the per-core
  array the whole-machine figure already sums, sliced by the cluster map each CPU publishes in
  IODeviceTree. Snapshot `cpu_p_pct`, `cpu_e_pct`. (R25)
- **The GPU row now says which pipeline stage is busy** — `GPU: 46% · Renderer 46% · Tiler 19%`,
  read from the same dictionary the device figure already came from, at no additional syscall.
  Snapshot `gpu_rend_pct`, `gpu_tiler_pct`. (R25)

### Changed

- **Renamed to `co-awareness` — one name, one env prefix, one state path, no compatibility layer.** The
  `MENUBAR_LOAD_RUNNER_*` surface is gone rather than aliased; the launcher, the compiled binary, the
  install directory and the LaunchAgent label (`ai.bera.coawareness`) are renamed with it; and
  `state.json` moves to `Application Support/co-awareness/` in a single silent migration on first GUI
  launch. Existing installs: re-run the installer. **Breaking** — the env-var surface above governs,
  so this is what takes the release to 2.0.0. (R26)
- **The nine readers moved behind a `TelemetryCore` the GUI owns but no longer defines.** No
  behavioral change to the app; it is what lets one set of readers serve both the status item and
  `--once` without either shaping the other.
- **`CO_AWAKE_FORCE_BATTERY` now pins the charge on the reader itself**, so Keep Awake's
  suspension policy and the battery readout can no longer disagree about the same battery in the same
  run — and the hook now also works on a desktop Mac, where it previously went unread.
- **The `IOReport` binding is now shared** by the Neural Engine and bus readers — one `dlopen`, one
  symbol table, a separate narrow subscription each. No behavioral change to the ANE reading.

## [1.25.0] - 2026-09-12

### Added

- **The temperature row now says when macOS has started throttling the machine.** Once the system
  reports serious or critical thermal pressure, the row reads
  `Temperature: 98 °C · P-cores 92–98 °C · Thermal Throttling` — the sensor count steps aside, since
  a die reading alone can't tell you whether the kernel has begun clocking the hardware down, which
  is the thing that number is watched for. It is the *kernel's* throttling, kept distinct from this
  app slowing its own animation, which keeps its own `Slowing animation — …` line; and it shows on a
  fixed `--speed-multiplier` too, where that line is hidden by design and the menu previously said
  nothing about heat at all. No percentage comes with it: Apple Silicon manages clocks on-die and
  publishes a pressure level rather than a frequency cap, so a percentage here would be a number
  nothing measured. Nothing new is polled — the reading is one the app already observed.

## [1.24.0] - 2026-09-12

### Added

- **Option-click the menu bar item to turn Keep Awake on and off without opening the menu.** ⌥-clicking
  the creature — or either number slot — arms an indefinite hold, or releases whatever hold is running
  along with its window and its low-battery override. It is a shortcut *through* the submenu's own arm
  and disarm paths, not a second copy of them, so the battery pause, the arm-anyway rule and the 5%
  floor all apply to it unchanged. A plain click still opens the menu, a right- or Control-click still
  opens the menu, and ⌘-drag still rearranges the item.
- **The dropdown now reports the battery's own history: health, cycle count and capacity.** On a Mac
  with a battery, the `Battery` row reads `Battery: 80% · AC · 100% health · 113 cycles`, the state row
  names the condition and the capacity behind it (`Normal · 8478/8579 mAh`, or `Service Recommended`
  once health falls under 80% or the hardware reports a permanent failure), and hovering either row
  gives the full breakdown including the raw measured capacity. It reads `AppleSmartBattery` from the
  IORegistry with no privileges and, unlike every other reading here, **is never polled** — health and
  cycles move over months, so it is read once when you open the menu and dropped when you close it.
  Desktop Macs with no battery are unaffected: the reader finds no service and the menu stays as it was.

### Changed

- **The dropdown now opens on mouse release rather than on mouse press.** Reading a modifier requires
  the status item's button action, which only fires on release; an attached menu fires on press but
  never reports the modifier. This is the cost of the gesture above.

## [1.23.1] - 2026-09-11

### Fixed

- **A timed Keep Awake kept a 1 Hz redraw running while the icon was hidden.** The menu-bar countdown
  measured and relaid out its slot every second even with the status item behind the notch, in overflow,
  on another Space, or with the display asleep. The countdown now reads the same occlusion verdict the
  animation does and stops with it, redrawing on resume so the slot never shows a stale second. A
  countdown in an open menu is unaffected.

## [1.23.0] - 2026-09-10

### Added

- **Keep Awake bound to a process (`--keep-awake-pid <pid>`).** Holds the Mac awake until that process
  exits, then releases automatically (`DispatchSourceProcess .exit` watch + 2s polling fallback). Menu
  item `Keep Awake ▸ Until a process exits…` resolves by pid or process name. Honors the battery band
  and 5% floor; deliberately never resumed after a reboot.
- **Surface countdown on the menu bar.** Active Keep Awake timed windows render a seconds-resolution
  countdown (`88:88` / `88:88:88` template, 0 pt jitter) directly in the active status bar slot.
  Displays the paused tone when conditions suspend the hold, and collapses cleanly on expiry or disarm.

### Fixed

- Countdown no longer freezes at `00:01` on the bar when a window elapses during a low-battery pause.
- Externally killed `caffeinate` now cleanly releases process-bound hold intent.

## [1.22.0] - 2026-08-02

### Added

- **Reduce Motion & Manual Freeze.** Honors system `Reduce Motion` accessibility preference by freezing
  animation at 0% CPU. Added manual `Settings ▸ Freeze Animation` toggle. Live telemetry automatically
  hands off to the label slot when frozen, ensuring metrics remain readable without motion.
- Added `MENUBAR_LOAD_RUNNER_LOG_ANIMATION=1` QA hook to verify freeze state and frame cursor.

## [1.21.0] - 2026-08-02

### Fixed

- **Precompile update before restart.** Replaced long restart delays by compiling updates in the
  background while the app remains live; restart now takes ~1 second.
- **Singleton guard precedes compilation.** Duplicate launches check `pgrep` before triggering `swiftc`.
- **Atomic binary rebuilds.** Compiles to a temporary file before invoking `rename(2)` to prevent
  crashing running instances paging Mach-O segments.
- Added `--precompile` launcher flag for decoupled compilation.

## [1.20.1] - 2026-08-01

### Fixed

- **Idle core cluster handling in temperature reader.** All-parked core clusters reporting 0 are now
  classified as idle readings (`≤30 °C`) rather than spurious missing data.

## [1.20.0] - 2026-08-01

### Added

- **Eighth load source: Max Die Temperature (`--load-source temperature`).** Unprivileged leading thermal
  signal reading performance-core sensors via shared `SMCClient`. Fixed absolute scaling (30 °C idle →
  100 °C ceiling) following the hottest core cluster without excessive polling overhead.

## [1.19.4] - 2026-08-01

### Fixed

- **Shared `SMCClient` singleton.** Consolidated kernel handles so fan and temperature readers share
  a single process-lifetime connection without opening redundant endpoints.

## [1.19.3] - 2026-08-01

### Changed

- Paused Keep Awake track line alpha lightened to `0.22` for optimal contrast across dark and light appearances.

## [1.19.2] - 2026-07-31

### Fixed

- Suspended Keep Awake now wears a distinct faint track line (`0.22` alpha) rather than going completely
  dark like `Off`, clarifying the distinction between intent paused and intent cleared.
- Added `paused=` and `tint=` telemetry to `MENUBAR_LOAD_RUNNER_LOG_AWAKE=1`.

## [1.19.1] - 2026-07-30

### Fixed

- Reordered Keep Awake submenu: machine sleep state and `Other Assertions` sit in Section 1 (This Mac);
  controls and radio groups sit in Section 2 (This App) to avoid contradictory UI sandwiches.

## [1.19.0] - 2026-07-30

### Added

- **System assertion telemetry (`IOPMCopyAssertionsByProcess`).** Queries machine-wide power management
  state to surface external sleep locks, holder names, and release deadlines directly in the menu.
- Three-tier track line visual indicator: full tone ($1.0\alpha$) for own hold, foreign tone ($0.45\alpha$)
  for external hold, paused tone ($0.22\alpha$) when suspended.

## [1.18.0] - 2026-07-29

### Added

- **Configurable battery release threshold (`--battery-threshold <pct|off>`).** Keep Awake auto-releases
  at configured battery fraction (6%–100%, default 20%). Enforces unyielding 5% critical hardware floor.
- Low-battery arm override: explicitly arming below threshold honors intent down to the 5% hard floor.

## [1.17.1] - 2026-07-29

### Fixed

- Fixed 100% CPU lockup when clicking the status bar item while already selected.

## [1.17.0] - 2026-07-29

### Added

- **Dynamic label side selection (`Settings ▸ Label Position`).** Switch label between Left and Right
  of the animation at runtime with 0 pt jitter using dual-item slot architecture (`labelItemLeft`/`labelItemRight`).

## [1.16.0] - 2026-07-29

### Fixed

- **Zero-jitter layout guarantee.** Swapped auto-sizing status items for fixed template reservations,
  monospaced digits, and U+2007 figure-space padding, eliminating lateral jitter on value oscillations.

## [1.15.2] - 2026-07-28

### Fixed

- Fixed missing slot reservations causing adjacent menu bar items to jitter during rate changes.

## [1.15.1] - 2026-07-28

### Changed

- Expanded CLI parameter parsing to accept inline percentages and decimal values uniformly.

## [1.15.0] - 2026-07-28

### Added

- **Custom status bar text overlay (`--label <text>`).** Added static text label slot alongside runner.

## [1.14.0] - 2026-07-26

### Added

- **Atomic state persistence (`StateStore`).** Persists Keep Awake windows, label modes, and battery
  thresholds across relaunches to `~/Library/Application Support/menubar-load-runner/state.json`.

## [1.13.1] - 2026-07-26

### Fixed

- Hardened Keep Awake window recovery to prevent clock resets when resuming from condition suspensions.

## [1.13.0] - 2026-07-26

### Added

- **CLI launch-time Keep Awake (`--keep-awake <duration>`).** Accepts durations (`30m`, `2h`) at startup.
- Enforced 5% critical battery emergency safety floor.

## [1.12.0] - 2026-07-25

### Added

- **Timed Keep Awake duration presets.** Added preset windows (`30m`, `1h`, `2h`, `4h`, `8h`, `Custom…`)
  spawning `caffeinate -t <seconds>`.

## [1.11.2] - 2026-07-24

### Fixed

- Upgraded `caffeinate` invocation to `-di` (preventing display and idle sleep) for reliable Apple Silicon hold.
- Created status label slot up front to prevent wide GIF presets pushing numbers under the MacBook notch.

## [1.11.0] - 2026-07-16

### Added

- Merged Keep Awake on/off and color selection into a unified submenu with Graphite, Mauve, and Sage tints.

## [1.10.1] - 2026-07-16

### Changed

- Hardened standalone `install.sh` and `uninstall.sh` scripts; expanded test coverage.

## [1.10.0] - 2026-07-15

### Added

- **Seventh load source: Battery discharge rate (`--load-source battery`).** Unprivileged `IOPS` reader
  mapping discharge milliamps to animation speed via `ThroughputScaler`.

## [1.9.1] - 2026-07-15

### Fixed

- Fixed menu metric row formatting when switching between unbounded and percentage load sources.

## [1.9.0] - 2026-07-15

### Added

- Low battery auto-disengage at 20% charge fraction protecting laptop batteries from unattended drain.

## [1.8.0] - 2026-07-15

### Added

- **Integrated Keep Awake (first cut).** Spawns child `/usr/bin/caffeinate -w <pid>` bound to process lifetime
  with automatic thermal disengagement (`.serious` / `.critical`).

## [1.7.1] - 2026-07-10

### Changed

- Optimized vector tracing for runner silhouettes and fine-tuned aspect-ratio clamps.

## [1.7.0] - 2026-07-10

### Added

- Added live 60-second vertical bar sparkline (`LoadHistoryView`) inside status dropdown menu.

## [1.6.1] - 2026-07-10

### Fixed

- Corrected ThroughputScaler contraction headroom to prevent animation jitter under bursty I/O.

## [1.6.0] - 2026-07-10

### Added

- **Adaptive ThroughputScaler (ported from Linux `btop`).** Normalizes unbounded network, disk, and
  swap rates with asymmetric headroom (1.3x up, 3.0x down) and hysteresis debounce counters.

## [1.5.1] - 2026-07-10

### Changed

- Separated active load throttle indicator into dedicated menu status line.

## [1.5.0] - 2026-07-09

### Changed

- Subtracted 55% idle RAM baseline floor so macOS wired memory doesn't pin idle animation to full speed.

## [1.4.0] - 2026-07-09

### Changed

- Network, Disk, and Fan sources report independent axes (rx/tx, read/write, individual fan RPMs).
- Unified GIF frame cropping to single alpha union bounding box, eliminating frame-to-frame aspect wobbles.

## [1.3.0] - 2026-07-09

### Added

- **Sixth load source: Fan tachometers (`--load-source fan`).** Unprivileged SMC reader for fan RPMs.

## [1.2.2] - 2026-07-09

### Changed

- Vector-traced dog silhouette presets with `potrace` for smooth Retina edges.
- Added positional argument forgiveness for CLI load-source keywords.

## [1.2.1] - 2026-07-09

### Added

- Added project cover page (`docs/cover.html`) and asset build tooling.

## [1.2.0] - 2026-07-07

### Added

- Chihiro walk-cycle presets (`chihiro`, `chihiro-white`, `chihiro-black`).

## [1.1.3] - 2026-07-07

### Fixed

- Resolved relative resource paths for LaunchAgent `launchd` compatibility; aspect-fitted About dialog icon.

## [1.1.2] - 2026-07-07

### Changed

- Modularized LaunchAgent install documentation.

## [1.1.1] - 2026-07-07

### Fixed

- Eliminated race condition between `launchctl bootout` and `bootstrap` during login item re-installation.

## [1.1.0] - 2026-07-07

### Added

- Start-at-login LaunchAgent installer and uninstaller (`scripts/install-login-item.sh`).

## [1.0.0] - 2026-07-07

### Added

- Initial stable release.
- Native macOS status bar load visualizer (Swift + AppKit, single-file unbundled build, zero Xcode).
- 5 unprivileged load readers (CPU, Memory+Swap, GPU, Network, Disk).
- 9 built-in presets in `gifs/presets.json` (dog, horse, Totoro).
- Occlusion pausing (0% CPU under notch/sleep), vsync `CADisplayLink` game loop, thermal/power self-throttling.
- Zsh launcher with singleton enforcement and detached execution.
