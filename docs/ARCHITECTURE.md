# ARCHITECTURE — As-Built System Architecture & Technical Specifications

> **Canonical as-built architecture document for co-awake.**
> **Source ground truth:** `CoAwake.swift`, `awake` (launcher), `VERSION`, `gifs/presets.json`.
> **Scope:** Complete architectural specifications, subsystem topologies, concurrency models, telemetry algorithms, and system invariants.

---

## 0. Document Routing & ADLC Taxonomy (Canonical Ground Truth)

All repository documentation lives in `docs/`. The repository root holds only `README.md` (entry point: what it is, install, and routing to `docs/RUNBOOK-user-manual.md` for usage and here for design), `CLAUDE.md` / `AGENTS.md` (agent instructions) and `ADLC.md` (the development lifecycle: decision rights, review, gates, release and delivery).

**This document (`docs/ARCHITECTURE.md`) is the canonical routing umbrella and as-built architectural ground truth.** Detailed subsystem designs and invariants reside here rather than in `CLAUDE.md`.

```
   docs/
   +-- ARCHITECTURE.md          <-- You are here: system topology, subsystem specs (§1–§13),
   |                              telemetry algorithms, invariants, parameter reference, release hygiene.
   +-- RUNBOOK-user-manual.md     How people and agents use it: scenarios, menu map, reading
   |                              `snapshot` (absent key = unknown), CLI cheat sheet, FAQ.
   +-- ROADMAP.md                 The standing product tracker: candidate backlog (R<n>).
   +-- RESEARCH-<topic>.md        External peer surveys and ecosystem research (e.g. peer-survey.md);
   |                              facts-only, dated evidence outside the ADLC landing chain.
   +-- PLAN-<topic>.md            Active feature / issue design and implementation plans;
   |                              distilled into ARCHITECTURE.md upon landing, then `git rm` deleted.
   +-- HANDOFF-<topic>.md         Context for another thread's in-progress work; `git rm` deleted by
   |                              whichever thread acts on it.
   +-- media/                     Public landing page (media/cover.html) and visual assets.
   +-- .agents/skills/<name>/    Agent-executable operational workflows (build-visuals, etc.; symlinked from .claude/skills).
```

### Document Taxonomy & Lifecycle Table

| Document Type | Naming Convention | Lifecycle & Purpose |
|---|---|---|
| **Roadmap** | `docs/ROADMAP.md` | Single standing tracker for open candidate backlog (`R<n>`). Never deleted. |
| **Plan / Proposal** | `docs/PLAN-<topic>.md` | Active feature design, options, and verification checklist. **Absorbed into `docs/ARCHITECTURE.md` upon landing, then immediately deleted (`git rm`)**. |
| **As-Built Architecture** | `docs/ARCHITECTURE.md` | Canonical description of what the code actually is, system boundaries, architectural decisions, and declined proposals with rationale. Updated only after code lands and stabilizes. |
| **User Manual** | `docs/RUNBOOK-user-manual.md` | Lives with the system. Task-oriented usage for people (menu bar) and agents (`snapshot`, `status`): scenarios, interpretation of readings, CLI cheat sheet, FAQ. Explains *when and how to use* what this document specifies; mechanism and rationale stay here, and the flag reference stays in `awake --help`. |
| **Thread Handoff** | `docs/HANDOFF-<topic>.md` | Transient. Re-verify commands with expected SHAs, changes made outside the receiving branch, rebase conflicts and their resolution, rulings in force; open obligations stay in `docs/ROADMAP.md` or a PLAN and are only pointed to. Whichever thread acts on it, from any agent, deletes it (`git rm`) in that same change set. Global rule: `~/.agents/docs/ARCH-doc-taxonomy.md` §3.4. |
| **External Research** | `docs/RESEARCH-<topic>.md` | Public surveys and external benchmarks. Does not enter the ADLC landing cycle; retained as dated evidence. |

- **Strict Document Kinds:** No invented prefixes (`REPORT-`, `DESIGN-`, `TODO-`, `LESSONS`, `RUNBOOK-`, `JOURNAL`).
- **One Fact, One Place:** Do not duplicate subsystem contracts across README, help text, and docs. State facts once and cross-reference.
- **Pure ASCII Diagrams:** All system diagrams must use standard ASCII characters (`+ - | = v ^ < >`), avoiding box-drawing characters.
- **Editing Rule:** Always use the dedicated Edit tool rather than `sed` to avoid mangling formatting.

---

## 1. System Topology & Architectural Philosophy

co-awake is a single-file, unbundled native macOS menu bar application written in Swift and AppKit. It visualizes real-time hardware telemetry by driving the playback rate of an animated status-bar GIF and providing an integrated live diagnostic dashboard with built-in sleep inhibition.

There is **one CLI grammar for two kinds of caller, three entry paths, and one shared telemetry engine**. The first argument is always a verb, every setting is a named flag, and every command answers with one JSON line — so an agent drives the app over argv while a person uses the menu. `start` (the default verb) is the GUI: it launches the status bar visualizer, or forwards its settings to the instance already running (§ 8.4). `snapshot` is a single-shot JSON reading of the physical hardware for non-visual consumers (§ 4.7); `status` reports whether an instance is resident and its sleep hold (§ 8.3); `presets` lists `gifs/presets.json` (§ 9.1). The paths are strictly partitioned: `status` inspects process and state files without initializing telemetry readers; `snapshot` and the GUI share `TelemetryCore` and nothing else.

```
                      +---------------------------------+
                      |          co-awake           |
                      |         (Zsh launcher)          |
                      +---------------------------------+
                                       |
        +------------------------------+------------------------------+
        | status                       | snapshot                     | start (default verb)
        | (pre-guard, pre-compile)     | (pre-guard, pre-compile)     | guard -> forward, or compile -> detach
        v                              v                              v
+-------------------------------+ +-------------------------------+ +-------------------------------+
| Status Query Path             | | Snapshot Path                 | | CoAwakeApp (GUI)          |
|                               | |                               | |                               |
| ProcessProbe.newestMatch      | | sample, wait, sample again    | | status items, menu, labels    |
| StateStore.load() (read-only) | | one JSON line, exit 0         | | Keep Awake, state.json        |
| one JSON line, exit 0         | |                               | | CADisplayLink game loop       |
|                               | | no NSApplication              | | speed mapping 0..1            |
| no NSApplication              | | no state.json                 | |                               |
| no TelemetryCore / readers    | | no ProcessProbe               | |                               |
+-------------------------------+ +-------------------------------+ +-------------------------------+
                                                   |                                 |
                                                   +----------------+----------------+
                                                                    v
                                                  +------------------------------------+
                                                  | TelemetryCore                      |
                                                  |                                    |
                                                  | ten unprivileged hardware readers  |
                                                  | probes, log scale, physical units  |
                                                  |                                    |
                                                  | not its business: AppKit, speed    |
                                                  | mapping, Keep Awake, state.json    |
                                                  +------------------------------------+
                                                                    |
                         +-----------------+------------------------+----+-------------------+
                         v                 v                             v                   v
                  +---------------+ +---------------+             +---------------+ +-----------------+
                  | Mach          | | IOKit         |             | SMCClient     | | IOReportClient  |
                  | CPU (total,   | | GPU (device,  |             | Fan RPM,      | | ANE power (W),  |
                  |  P/E cluster),| |  rend/tiler), |             | Max die temp  | | DRAM bus BW     |
                  | Memory & swap | | Network, Disk,|             | (binary search| | (AMCC histogram |
                  |               | | Battery mA/diag             |  key table)   |  midpoint GB/s)   |
                  +---------------+ +---------------+             +---------------+ +-----------------+
```

### Core Design Tenets & System Boundaries

1. **Read-Only Telemetry & The Observer Principle:** The observer must never become the load. The application samples aggregate physical hardware capacity via $O(1)$ Mach and IOKit counters without modifying system governors or traversing per-PID task trees (§ 4.10). Rendering frame rate throttles down under thermal or battery strain (§ 5.2).
2. **Zero-Xcode Single-File & Unbundled Binary:** The entire runtime resides in `CoAwake.swift` (~8.3k lines) compiled via `swiftc -O -strict-concurrency=complete`. Direct Mach-O execution avoids `.app` bundle complexity, code signature sealing that blocks in-place atomic recompilation, and Apple Developer notarization overhead (§ 2).
3. **Pure User-Space & Kernel Lifetime Binding:** Every metric is collected via unprivileged Mach, IOKit, SMC, and IOReport interfaces. Sleep prevention is strictly bound to child process lifetimes (`caffeinate -di -w <pid>`), guaranteeing automatic kernel reclamation on termination and prohibiting persistent NVRAM mutations via root `pmset` (§ 7.5).
4. **Jitter-Free Menu Bar Geometry:** Status item widths are strictly reserved using figure-space padding (U+2007) and monospaced tabular digits, preventing variable-width telemetry readings from triggering WindowServer lateral layout reflows (§ 6.1).
5. **Single-Process, CLI-First Architecture:** Directly invokable via standard CLI argv with side-effect-free query paths (`snapshot`, `status`, `presets`) and an idempotent `start` that changes a running instance through a file spool and a signal (§ 8.4). Background daemon sockets, IPC servers, and embedded protocol parsers (e.g. MCP) are excluded, eliminating idle memory footprint and orphan socket hazards (§ 4.7, § 8.3).
6. **Self-Contained Dotfile Philosophy:** Runner presets and configuration reside entirely in local Git-tracked files (`gifs/`) or explicit filesystem paths. Remote asset downloads and online repositories are excluded, guaranteeing full offline operation, transparent auditability, and zero network attack surface (§ 9.1).

---

## 2. Launcher & Compilation Lifecycle

Execution is governed by the `co-awake` zsh script: verb dispatch, the singleton guard, compilation, and detached execution. It parses no setting and keeps no help text — both belong to the binary, so neither can drift.

```
                            +--------------------------------+
                            |   co-awake <verb> [flags]  |
                            +---------------+----------------+
                                            |
        +-----------------------------------+-----------------------------+
        | --help, status, snapshot,         | build                       | start (default)
        | presets, any refused word         |                             |
        v                                   v                             v
 +------------------------+     +------------------------+   +------------------------+
 | binary built?          |     | compile_if_stale       |   | singleton guard:       |
 | yes: exec it, argv     |     | exit 0, or 1 if swiftc |   | pgrep -U <uid>         |
 |      unchanged         |     | failed; starts nothing |   | (skipped with --extra) |
 | no:  exit 2, name      |     +------------------------+   +-----------+------------+
 |      `build`           |                                              |
 +------------------------+                               +--------------+--------------+
                                                          |                             |
                                                     match found                     no match
                                                          |                             |
                                                          v                             |
                                          +-------------------------------+             |
                                          | --foreground given? exit 1    |             |
                                          | else run binary as a child,   |             |
                                          | CO_AWAKE_FORWARD_ONLY=1:  |             |
                                          |  validate, spool, SIGUSR1,    |             |
                                          |  reply, exit 0 / 1 / 2        |             |
                                          | exit 3 (instance gone):       |             |
                                          |  fall through to the launch   +------------>|
                                          +-------------------------------+             |
                                                                                        v
                                                                        +-------------------------------+
                                                                        | compile_if_stale              |
                                                                        | swiftc -> .new -> mv, or the  |
                                                                        | interpreted `swift` fallback  |
                                                                        +---------------+---------------+
                                                                                        |
                                                                                        v
                                                                        +-------------------------------+
                                                                        | detached: nohup, reply        |
                                                                        |  {"action":"started",...}     |
                                                                        | --foreground: exec            |
                                                                        +-------------------------------+
```

### Compilation Mechanics

- **Dispatch Ahead of Guard and Compile:** `--help`, `status`, `snapshot`, `presets`, and any word the grammar refuses go straight to the binary, ahead of toolchain checks, the singleton guard and any compile. The launcher replaces itself via `exec`, or exits 2 naming `build` when there is no binary yet. None of them writes or locks anything, so a query never pays compile latency or races a running instance, and a refused spelling is answered on the terminal instead of in a detached log.
- **Atomic Rename & Ad-Hoc Signing Identifier:** When compiling, the launcher outputs to `CoAwake.new`, stamps the Mach-O binary's embedded `CodeDirectory` identifier as `com.binle.coawake` (`codesign -fs - -i com.binle.coawake`) so it matches the LaunchAgent label rather than the temporary filename `CoAwake.new`, and invokes `mv` (`rename(2)`) over `CoAwake`. This guarantees that an existing live process paging from the Mach-O binary does not crash during a rebuild, while satisfying macOS Background Task Management (BTM) and EDR code-signature verification.
- **`build`:** Exposes the compilation branch without launching the process. Used by the in-app self-updater to build newly pulled source code while the current instance remains live, and by `install.sh` and the login-item installer.
- **Singleton Guard Before Compile:** On the `start` path, `pgrep -U "$(id -u)"` executes strictly before `compile_if_stale`, ensuring that duplicate launch requests never attempt concurrent compilation against the same target binary. A match means `start` forwards instead of launching (§ 8.4), with no compile: the resident process runs the previous build, and the binary on disk was built from it.
- **Strict Concurrency Safety:** Compiled with Swift 5 `-strict-concurrency=complete`. All UI and state-managing classes are annotated `@MainActor`.
- **Interpreted Fallback & Singleton Scope:** If `swiftc` compilation or the ad-hoc `codesign` fails, or toolchain elements are unavailable, the launcher falls back to interpreted execution via `swift CoAwake.swift`. This degraded emergency fallback is intentionally not singleton-guarded: the launcher's singleton check (`pgrep -U "$(id -u)" -f "/CoAwake( |$)"`) explicitly matches the compiled binary path to avoid false positives against editors holding `CoAwake.swift` open or background `swiftc` builds, while the interpreted fallback process executes directly under `/usr/bin/swift`.

---

## 3. Rendering Pipeline & Game Loop Engine

The visualizer transforms raw GIF frames into an aspect-ratio-fitted, vsync-aligned status bar animation.

### 3.1 Transparent Padding Trimming (`trimTransparentPadding`)

Many raw pixel-art GIFs contain uniform transparent margins. At initialization:
1. Every frame in the GIF is scanned at the raw pixel level (`CGImage` provider).
2. Alpha components below `Tuning.alphaVisibleThreshold` (3) are treated as transparent.
3. A single union bounding box is computed across all frames to prevent frame-to-frame shifting.
4. Frames are cropped to this union bounding box, deriving the canonical aspect ratio (`currentGifAspect`).

### 3.2 Dynamic Aspect & Slot Length Derivation

Width is not a fixed constant. It is derived at runtime:
$$\text{slotLength} = \max\left(\text{menuBarHeight} \times \text{clamp}(\text{aspect}, \text{minAspect}, \text{maxIconAspect}), \text{minBaseSlotWidth}\right)$$
- `Tuning.minAspect` = `0.01`
- `Tuning.maxIconAspect` = `6.0`
- `Tuning.minBaseSlotWidth` = `18.0 pt`
- Sizing is refreshed whenever a new GIF preset is loaded via `applySizing()`, triggering `updateRenderedFrames()`.

### 3.3 Vsync-Aligned Game Loop

On macOS 14+, the animation is driven by a `CADisplayLink` bound to the status item's button view (`NSView.displayLink(target:selector:)`). On older macOS releases, a 60 Hz fallback `Timer` (`Tuning.gameLoopFallbackInterval`) is used.

```swift
// Abridged from CoAwake.advanceFrames(now:) — elided: the empty-frames guard
// and the first-tick latch (lastTickTime == 0 returns without advancing).
let delta = now - lastTickTime
lastTickTime = now
// A backwards jump or a gap larger than maxFrameAdvanceDelta is DROPPED, not replayed and
// not resynced here: the next tick simply resumes from the current frame.
guard delta > 0, delta <= Tuning.maxFrameAdvanceDelta else { return }

accumulatedFrameTime += delta
var advanced = false
while true {
    let baseDelay = baseDurations[frameIndex]                              // this frame's GIF delay
    let requiredDelay = max(baseDelay / speedMultiplier, Tuning.minGifFrameDelay)
    if accumulatedFrameTime >= requiredDelay {
        accumulatedFrameTime -= requiredDelay
        frameIndex = (frameIndex + 1) % baseDurations.count
        advanced = true
    } else { break }
}
if advanced { renderCurrentFrame() }                                        // layer.contents = image
```

- **Speed is a divisor on each frame's own delay**, not a multiplier on elapsed time, and the result
  floors at `Tuning.minGifFrameDelay` (0.02s) so a fast preset can't outrun the display link.
- **`speedMultiplier` is read live**, so a speed change takes effect on the next tick without
  restarting the driver.
- **Sleep/Occlusion gaps are dropped, not replayed:** a delta over `Tuning.maxFrameAdvanceDelta` (1.0s) — sleep, occlusion, a clock jump — returns without advancing, so the animation resumes from the current frame instead of catching up in a burst. An explicit `resetGameLoopTiming()` exists for the *frame-source switch* and driver-(re)start paths, not for this one.

---

## 4. Hardware Telemetry & Scaling Subsystems

The application includes ten unprivileged telemetry monitors, owned by `TelemetryCore` (§ 4.7) and sampled by the GUI every 2 seconds (`Tuning.loadSampleInterval`).

```
+-----------------------------------------------------------------------------------------------------------------------+
|                                                  Telemetry Monitors                                                   |
+------------------------+---------------------------+-----------------------+------------------------------------------+
| Monitor Class          | Primary Kernel/Mach API   | Native Reading Unit   | Normalization / Scaling Model            |
+------------------------+---------------------------+-----------------------+------------------------------------------+
| CPULoadMonitor         | host_processor_info()     | Core tick deltas      | Direct percentage (0.0..1.0); P/E split  |
| MemoryLoadMonitor      | host_statistics64()       | Pages, swapins/outs   | Direct RAM used fraction (0.0..1.0)      |
| GPULoadMonitor         | IOReport + IOAccelerator  | GPUPH residency %     | Direct percentage (0.0..1.0); Rend/Tiler |
| SMCClient (Fan)        | AppleSMCKeysEndpoint      | F{n}Ac / F{n}Mx RPM   | Fastest fan RPM / Max RPM (0.0..1.0)     |
| SMCClient (Temp)       | AppleSMCKeysEndpoint      | Tpx/Tex / Tp*a max °C | Direct 0°C .. 100°C linear clamp         |
| NetworkLoadMonitor     | getifaddrs() (AF_LINK)    | Interface byte deltas | Stateless log10 scale (0.1..1000 MiB/s)  |
| DiskLoadMonitor        | IOBlockStorageDriver      | Drive byte deltas     | Stateless log10 scale (1..10000 MiB/s)   |
| BatteryLoadMonitor     | IOKit Power Sources       | Charge %, Discharge A | Direct charge fraction (0.0..1.0)        |
| ANELoadMonitor         | IOReport (Energy Model)   | Millijoules delta     | Stateless log10 scale (0.1..10 W)        |
| BandwidthLoadMonitor   | IOReport (PMP / DCS BW)   | AMCC residency hist   | Stateless log10 scale (10..1000 GB/s)    |
+------------------------+---------------------------+-----------------------+------------------------------------------+
```

Two readers publish a second figure on the row they already own rather than a row of their own: the
CPU's P/E cluster split (§ 4.1) and the GPU's Renderer/Tiler split (§ 4.9). Neither is a source, so
neither can drive the animation — they answer *which part* of a chip the driving figure came from.

### 4.1 CPU Load Monitoring (`CPULoadMonitor`)

- Mach call: `host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, ...)`.
- Computes tick deltas across all system cores directly over the sampling window (no artificial EMA lag):
  $$\Delta \text{total} = \Delta \text{user} + \Delta \text{system} + \Delta \text{nice} + \Delta \text{idle}$$
  $$\text{currentUtilization} = \frac{\Delta \text{user} + \Delta \text{system} + \Delta \text{nice}}{\Delta \text{total}}$$

**The P/E cluster split.** The same tick deltas, summed per cluster instead of per machine. It answers a
different question from the figure above it: four saturated E-cores and four saturated P-cores both
read 35% on an M4 Max, and they are different machine states with different thermal futures.

The slice is by **published cluster membership**, never by index order. Each CPU appears in
IODeviceTree as an `IOPlatformDevice` carrying `cluster-type` (`"E"` / `"P"`) alongside
`logical-cpu-id`, which is the index into the Mach array; the map is read once, at the first sample.

> Do **not** derive the grouping from `hw.perflevel<n>.logicalcpu` instead. Measured on an M4 Max,
> `perflevel0` *is* Performance (12 cores) while the Mach index order is **E-first** (cpu0–3 are the
> E cluster), so slicing the first `perflevel0` entries as P reports the E cluster's load as P. The
> result is a plausible number that is wrong — the failure mode that survives review.

Validated against IOReport's own per-core residency (group `CPU Stats`, subgroup
`CPU Core Performance States`) read in the same window: under a pinned background-QoS load
P 3.2% / E 100.0% here against P 3.6% / E 100.0% there, and under a plain spin P 68.4% / E 26.9%
against P 68.6% / E 28.9%. Within a couple of points, for **no syscall at all** — which is why the
split reads the array already in hand rather than opening a second IOReport subscription on the
default source's every tick.

A machine that publishes no cluster map (Intel, and anything else that answers none) has no split:
the `Diagnostics ▸` CPU row is hidden and the snapshot keys are absent. The whole-machine figure is unaffected.

### 4.2 Memory & Swap Monitoring (`MemoryLoadMonitor`)

- **RAM Used Fraction:** Derived from `host_statistics64(HOST_VM_INFO64)` — measured from what is
  *reclaimable*, not from a sum of "used" buckets, which is why it reads higher than Activity Monitor
  (a deliberate approximation, documented at the call site):
  $$\text{availablePages} = \text{free\_count} + \text{purgeable\_count} + \text{external\_page\_count}$$
  $$\text{currentUsedFraction} = 1 - \frac{\text{availablePages} \times \text{pageSize}}{\text{totalPhysicalRAM}}$$
  `currentUsedFraction` directly drives both the animation speed and the trace chart (1:1 with the displayed percentage).
- **Swap Capacity & Paging Rate:** Measures `vm.swapusage` capacity and delta of `swapins` + `swapouts` over elapsed wall time $\Delta t$, surfaced in `Diagnostics ▸` and `snapshot` (`swap_mibs`).

### 4.3 SMC Sensor Architecture (`SMCClient`)

`SMCClient` is a thread-safe singleton communicating with `AppleSMCKeysEndpoint` using the standard 80-byte `SMCKeyData` protocol structure.

```
                          +---------------------------+
                          |   SMCClient.ensureOpen()  |
                          | IOServiceOpen("AppleSMC")  |
                          +-------------+-------------+
                                        |
                                        v
                          +---------------------------+
                          | Discover Key Count (#KEY) |
                          +-------------+-------------+
                                        |
                                        v
                          +---------------------------+
                          | Binary Search Key Table   |
                          |   for Target Prefix (Tp*) |
                          +-------------+-------------+
                                        | ~115 calls (20ms) vs 3385 full scan (600ms)
                                        v
                          +---------------------------+
                          | Filter & Read Sensor Data |
                          | (Command 8 / readBytes)   |
                          +---------------------------+
```

- **Binary Search Key Table Discovery:** Instead of sequential table scans (~600ms) or guesswork, `SMCClient.floatKeys(withPrefix:)` uses binary search across the ascending SMC key table (~20ms), discovering dynamic fan (`F{n}Ac`) and temperature (`Tp**` / `Te**`) keys across Intel and Apple Silicon chips.
- **Die Temperature Mapping:** Reads hottest live cluster/core sensors (even-indexed `Tpx*` / `Tex*` live cluster maxima on M4+, excluding odd-indexed peak-hold registers `Tpx1/3/5/9/B/D` and `Tex1/3`; falling back to `Tp*a` / `Te*a` per-core sensors on M1–M3 and excluding synthetic `*x`/`*z`/`*b` offset keys). Mapped linearly across $0^\circ\text{C} \dots 100^\circ\text{C}$ (`Tuning.temperatureCeilingCelsius`):
  $$\text{loadFraction} = \text{clamp}\left(\frac{T_{\text{max}}}{100.0}, 0.0, 1.0\right)$$

### 4.4 Stateless Logarithmic Scaling (`Tuning.logScale`)

For wide-dynamic-range rate signals without a percentage ceiling (network bytes/sec, disk bytes/sec, ANE watts, DRAM bus GB/s), `Tuning.logScale` maps $[0, \text{ceiling}]$ monotonically and statelessly to $[0, 1]$:

$$\text{load}(x) = \text{clamp}\left(\frac{\log_{10}(1 + x / \text{unit})}{\log_{10}(1 + \text{ceiling} / \text{unit})},\ 0.0,\ 1.0\right)$$

- $x = 0$ maps continuously to $0.0$ without discontinuity;
- Each order-of-magnitude step above `unit` adds an equal visual band across the 12-bar trace chart and speed range;
- Zero state, zero history drift: the same physical rate always maps to the exact same bar height and animation speed.

### 4.5 The `IOReport` Binding & Neural Engine Power (`IOReportClient`, `ANELoadMonitor`)

The only private API in the app, and the two readers built on it. It exists because the NPU is the one busy
state the other nine cannot see: on-device inference (Apple Intelligence, CoreML, MLX's ANE backend,
Vision) runs the Neural Engine while CPU and GPU utilization sit near idle, so every other source
reports a quiet machine while it is working hard.

**Why `IOReport` does not breach the unprivileged tenet.** `IOReport` is the user-space interface
`powermetrics` reads energy from — no root, no kext, no entitlement, no system state mutated. What it
lacks is a public *header*, not permission. The entry points are therefore bound at runtime with
`dlopen`/`dlsym` behind `@convention(c)` signatures, and every failure along that path (missing dylib,
missing symbol, missing group, missing rail) collapses into `isAvailable == false` — never a trap, and
never a fabricated reading. This keeps the single-file, zero-dependency build intact: no bridging
header, no linker flag, no `Package.swift`.

**The dylib path is load-bearing.** As of macOS 26 there is no `IOReport.framework` on disk *or in the
dyld shared cache*, so `dlopen` of the framework path fails outright. The symbols ship in
`/usr/lib/libIOReport.dylib`.

**One binding, one subscription per reader.** `IOReportClient` holds the `dlopen` and the symbol
table; each reader opens its own subscription through it. The binding is shared because a second
`dlopen` would leave two copies of the symbol list to keep in step, and `IOReportClient.shared`
being non-nil *is* "the library is bound", so no reader carries its own probe flag for it. The
subscriptions are **not** shared: each is narrowed to the rows its reader may see, and the per-sample
cost is the kernel round trip over the subscribed set — measured here at ~3 ms for a single row
against ~10 ms for the whole `DCS BW` group. A merged subscription would charge every reader for
every other reader's rows.

**Stateful delta sampling, not a point read.** Unlike every other monitor, `IOReport` is a
subscription API. A subscription is opened for the life of the process (the `SMCClient` precedent —
one long-lived handle, never a per-sample open), and a reading is the difference between two samples.
Both channel shapes come through the same delta: a **simple** channel carries one accumulated integer
(the ANE's millijoules), a **state** channel carries a residency histogram (the bus's
time-per-bandwidth-bucket, § 4.8).

```
           +-------------------------------------------------------------+
           |                     IOReportClient.shared                   |
           |   dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY) -> dlsym  |
           +------------------------------+------------------------------+
                                          |
                  +-----------------------+-----------------------+
                  | subscribe(...)                                | subscribe(...)
                  v                                               v
   +------------------------------+                +------------------------------+
   | ANELoadMonitor               |                | BandwidthLoadMonitor         |
   | Group: "Energy Model"        |                | Group: "PMP", Sub: "DCS BW"  |
   | Filter: keeps "ANE" row      |                | Filter: keeps "AMCC" rows    |
   +--------------+---------------+                +--------------+---------------+
                  |                                               |
                  v                                               v
   +------------------------------+                +------------------------------+
   | Subscription:                |                | Subscription:                |
   | IOReportCreateSubscription   |                | IOReportCreateSubscription   |
   | (&subscribed out-parameter)  |                | (&subscribed out-parameter)  |
   +--------------+---------------+                +--------------+---------------+
                  |                                               |
                  | Delta Sampling (2s GUI or snapshotWindow)     | Delta Sampling
                  v                                               v
   +------------------------------+                +------------------------------+
   | S1 = IOReportCreateSamples() |                | S1 = IOReportCreateSamples() |
   | S2 = IOReportCreateSamples() |                | S2 = IOReportCreateSamples() |
   | D  = CreateSamplesDelta(S1,S2)|               | D  = CreateSamplesDelta(S1,S2)|
   +--------------+---------------+                +--------------+---------------+
                  |                                               |
                  v                                               v
   +------------------------------+                +------------------------------+
   | Simple Channel (Accumulated):|                | State Channel (Residency):   |
   | P = delta_mJ / delta_sec => W|                | Weighted mean across bucket  |
   | Tuning.logScale(0.1..9.9 W)  |                |  midpoints => GB/s rate      |
   |                              |                | Tuning.logScale(10..1000GB/s)|
   +------------------------------+                +------------------------------+
```

- **The subscribed-channels out-parameter is not optional.** Passing `nil` makes
  `IOReportCreateSubscription` return `nil` on hardware that supports the API perfectly well — which
  would read as "no Neural Engine" on *every* Apple Silicon Mac. It must receive a real pointer.
- **Unit labels are read per row, never assumed.** One sample mixes units across rails — measured on an
  M4 Max, 322 of 328 channels report `mJ`, five `uJ`, and the GPU's own row `nJ`.
- **The channel list is filtered to the ANE rail before subscribing.** The group cannot be narrowed by
  subgroup (every energy row reports an empty one), so the desired-channel list is filtered by hand.
  This is a small win for this reader — 3.6 ms → 2.8 ms per sample+delta, because the cost is the
  kernel round trip and not the row count — but it states in code exactly which rail this reader may
  see, and on the bus's 94-row group (§ 4.8) the same narrowing is worth considerably more.
- **No sleep-gap special case is needed.** `elapsed` comes from `systemUptime`, which does not advance
  while the machine is asleep, and neither does the energy counter.

**Normalization.** Watts are unbounded and vary by chip tier, so the reading maps through `Tuning.logScale` (`unit = 0.1 W`, `ceiling = 9.9 W`). A power-gated NPU reads a hard, exact `0` (`0%` load); measured on an M4 Max: `0` W idle, 0.24–0.32 W under Vision accurate text recognition, and 1.4–3.7 W under image-featureprint, saliency, and body-pose inference.

**Accepted cost.** This is the most expensive reader in the suite. `IOReportCreateSamples` costs ~2.9 ms
per call and is effectively the entire per-tick cost (the delta and the single-row scan measure 0.001 ms
each), which no filtering on this side reduces. Measured on the real binary over a 20-sample window:
0.40% of a core with `--load-source ane` against 0.12% for `cpu`/`fan` and 0.18% for `temperature`. It is
paid only when ANE is the active source or during open-menu / `--show-all-sources` sampling — active-only sampling is
unchanged — and it buys the one signal nothing else in the app can report.

### 4.6 Battery Telemetry & Static Diagnostics (`BatteryDiagnosticsReader`)

Battery telemetry operates across two distinct time domains to honor the unprivileged, minimal-footprint tenet:

1. **High-Frequency Dynamic Telemetry (`BatteryLoadMonitor`)**:
   - Sampled periodically during active telemetry.
   - Reads battery charge fraction (`0.0..1.0`) and instantaneous discharge current (`kIOPSCurrentKey`) via unprivileged `IOPSCopyPowerSourcesInfo()`.
   - Charge fraction directly drives the readout, trace chart, and animation speed uniformly; discharge current is surfaced in `Diagnostics ▸` and `snapshot` (`battery_a`).
2. **Static Health & Capacity Diagnostics (`BatteryDiagnosticsReader`)**:
   - Battery health and cycle counts are slow-moving hardware metrics that degrade over months, not seconds.
   - **Strict Zero-Polling Invariant**: Health diagnostics are **never** queried in the background 2s telemetry loop or vsync game loop.
   - **Menu-Gated Single Read**: Queried unprivileged from `AppleSmartBattery` via `IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))` strictly once on `menuWillOpen(_:)`, and cleared on `menuDidClose(_:)`.
   - **Normalizations**: Extracts mAh capacities (`FullChargeCapacity` / `AppleRawMaxCapacity`, `NominalChargeCapacity`, and `DesignCapacity`) from `AppleSmartBattery`'s nested `BatteryData` dictionary on Apple Silicon as well as top-level properties on Intel Macs, avoiding the top-level `MaxCapacity = 100` state-of-charge denominator trap. Computes service recommendation conditions when health falls below 80% or `PermanentFailureStatus != 0`.
   - **Presentation**: While loaded, adds health and cycles to the `Diagnostics ▸` battery row (`Battery: AC · 100% health · 113 cycles`), puts the condition and capacity into the status item's VoiceOver label (`Normal · 8478/8579 mAh`), and provides the root battery row's multi-line tooltip with granular mAh capacities. The root row itself stays one primary value (`Battery: 80%`).
   - **Graceful Desktop Omission**: On AC-only desktop Macs lacking an `AppleSmartBattery` service, the reader cleanly returns `nil`, and the menu seamlessly preserves standard desktop AC status with zero visual defects or overhead.
   - **Observability without behavior change**: `CO_AWAKE_LOG_BATTERY_DIAGNOSTICS=1` prints one line at launch and one per menu open. It reads a throwaway copy and never assigns the cached field, so the hook cannot make the menu render the diagnostics branch at a moment the menu was never open — the reason it is not wired into `sampleSystemLoad()` where the other `LOG_*` hooks sit.

`CO_AWAKE_FORCE_BATTERY=<pct>[:battery|:ac]` pins the charge and power state on `BatteryLoadMonitor` itself, not on a caller. Two places in the app read `IOPSCopyPowerSourcesInfo` — Keep Awake's suspension policy (§ 7.2) and this reader — and a hook honored by only one of them would let them disagree about the same battery in the same run. Current (mA) is left real: the hook simulates a charge and a power state, nothing else. On a desktop it also makes the reader *answer*, which is the only way a machine with no battery can exercise the path at all.

### 4.7 Telemetry Core & the `snapshot` Command

The unprivileged readers used to run inside a status item, so the only consumer of a reading was a pair of human eyes. `TelemetryCore` is the type that owns them; `snapshot` is the one way anything else asks. It answers for the *machine* only — the sibling question, about this app's own process and its sleep hold, is `status` (§ 8.3), which reaches no reader.

**Module boundaries.** Each row's *not its business* column names the canonical owner, so nothing has to be inferred:

| Module / Boundary | Owns | Not its business — canonical owner |
|---|---|---|
| `TelemetryCore` | Every reader, its availability probe and its normalization, plus the per-source dispatch (`sampleSource(_:elapsed:)`, `isSourceAvailable(_:)`, `hasSample(_:)`, `currentLoad(_:)`) and one `snapshot()` returning physical units | Speed mapping, menu text, labels, Keep Awake, `state.json` — all `CoAwakeApp` |
| `CoAwakeApp` | Everything on screen and every intent that persists; asks the core for readings | How a reading is taken — `TelemetryCore` |
| `co-awake` (launcher) | Singleton guard, `compile_if_stale`, detach — for **`start` only** | Telemetry; and on the `snapshot` path, compiling anything |
| Field projection / filtering | Caller piping to `jq` or JSON parsers | Not `snapshot` (no `--query`; rates require discrete delta window) |
| Admission decisions | Caller's workload orchestrator applying thresholds | Not `snapshot` (no `--check`; thresholds belong to caller; keeps `CO_AWAKE_FORCE_THERMAL` display-only) |
| Tool schema export | Calling agent harness native registry | Not `snapshot` (no `--tool-spec`; avoids duplicate schema drift without consumers) |
| Unattended sleep hold for an agent's job | The agent, via `caffeinate -i -w <pid>` bound to its own job | Not this app. Keep Awake is a person's menu control with a 5% floor and a persisted intent; a headless job needs a hold whose lifetime is the job's PID, which the system tool already gives with no resident process. Reopen if an agent needs something `caffeinate` cannot express |

The core never imports a display concept. It returns MB/s, °C, W, RPM, %, A — never the 0..1 driver value. Normalization to 0..1 (§ 4.4) stays inside `sampleSource`, where a rate reader produces its own 0..1 fraction, and nothing in a snapshot reads it. The core also never touches `state.json`: a snapshot describes the machine, not this app's intent, and a second writer would break the single-writer model (§ 8.2).

**Interface.** One flag, one schema, one sampling window:

| Property | Contract |
|---|---|
| Argument form | `snapshot` **takes no arguments.** Any flag with it is a usage error, not a silent ignore — every flag configures a GUI this path does not build |
| Output | Exactly one line on stdout, a JSON object, newline-terminated. Nothing else on stdout, ever — the usage error above prints to stderr *without* the usage block for this reason |
| Unavailable source | Its keys are **absent**. Never `null`, never a zero standing in for "no reading" |
| Honest telemetry | A key is printed only when the system stated it. A failed or unrecognized read is absent, never the benign value — see below |
| Side effects | None. No `NSApplication`, no status item, no `state.json` read or write, no `caffeinate`, no update check, no compile |
| Concurrency | Safe while a GUI instance runs, and safe in parallel with itself. It holds nothing and writes nothing |
| Exit | `0` a snapshot was printed (even if degraded) · `1` usage error · `2` binary not built (launcher only, names `build`) |
| Latency | One process start plus one sampling window. ~290 ms wall measured on an M4 Max, dominated by the window |

The rate readings (network, disk, swap, battery current, ANE) are counter deltas and do not exist at a single instant, so the path samples, waits `Tuning.snapshotWindow`, samples again against the *measured* gap, and prints. The budget is therefore a window, not a syscall: a sub-10 ms snapshot could only carry the point readings, and splitting the schema into fast keys and slow keys would be two schemas.

**Honest telemetry contract.** `snapshot` is the machine-vitals probe an agent reaches for before or during heavy work, and the keys an agent gates on — `memory_pressure`, `power_source`, `thermal`, `temp_c` — are exactly the ones where a fallback does damage. A fallback to `"normal"`, `"ac"`, `"nominal"` or a scale floor converts "could not ask" into a green light, and the caller cannot tell the two apart. So none exists: a refused `sysctl` (sandboxes return `EPERM`), an IOPS call with no answer, a UPS supply (neither word in the vocabulary), a thermal level this build cannot name, or every die cluster power-gated each leave the key out. The caller owns the decision for an absent key; absence means unknown, not fine. The GUI keeps its own fallbacks — a menu annotation that reads "nominal" for an unknown level misleads no automated decision — which is why `KernelThermalPressure` has a display read and a snapshot read.

`power_source` is determined from explicit IOPS power-source descriptions (`IOPSCopyPowerSourcesList`): it appears only when an explicit description confirms AC or battery. Empty description lists (such as a desktop Mac lacking smart battery descriptions), failed IOPS queries, UPS supplies, or conflicting states leave the key absent. The all-parked temperature case is the subtle one: when every cluster is parked, `perSensor` is empty so the menu states `"parked"`, and `snapshot` omits `temp_c` (`!temperatureMonitor.perSensor.isEmpty` ensures only actively measured sensors emit `temp_c`).

**Schema.** `v` is the contract version and the only field always present; every other key appears when its reader answered. Names carry their unit — `_mibs` is MiB/s (the menu writes "MB/s" as display shorthand: same number, not a second fact). Adding a field is not a version bump; removing one or changing what it means is, and consumers read by key and ignore what they do not know.

```json
{"v":1,"power_source":"ac","memory_pressure":"normal","cpu_pct":14.2,"cpu_p_pct":9.8,"cpu_e_pct":27.4,"cpu_p_cores":12,"cpu_e_cores":4,"mem_pct":41.0,"swap_mibs":0.00,"bw_gbps":58.3,"gpu_pct":28.0,"gpu_rend_pct":26.0,"gpu_tiler_pct":11.0,"net_rx_mibs":1.40,"net_tx_mibs":0.20,"disk_read_mibs":0.00,"disk_write_mibs":3.10,"fan_rpm":[2160],"battery_pct":96.0,"battery_a":0.80,"battery_health_pct":100.0,"battery_cycles":116,"temp_c":78.0,"thermal":"nominal","ane_w":0.00}
```

| Field | Unit | Reader | Absent when |
|---|---|---|---|
| `v` | int | — | never |
| `power_source` | `"ac"` · `"battery"` | IOPS power source descriptions | IOPS gave no answer, no explicit battery description, or supply is a UPS |
| `memory_pressure` | `"normal"` · `"warn"` · `"critical"` | `sysctl kern.memorystatus_vm_pressure_level` | `sysctl` refused (e.g. sandbox `EPERM`) or returned a value outside 1/2/4 |
| `cpu_pct` | % | `CPULoadMonitor` | never (Mach always answers) |
| `cpu_p_pct` · `cpu_e_pct` | % | `CPULoadMonitor` cluster split (§ 4.1) | no published cluster map — both absent together, never one |
| `cpu_p_cores` · `cpu_e_cores` | int | `CPULoadMonitor` topology counts | no published cluster map — both absent together |
| `mem_pct` | % | `MemoryLoadMonitor` raw used fraction | never |
| `swap_mibs` | MiB/s | `MemoryLoadMonitor` swap rate | swap counters unreadable |
| `bw_gbps` | GB/s | `BandwidthLoadMonitor` (§ 4.8) | no AMCC bus histogram |
| `gpu_pct` | % | `GPULoadMonitor` | no readable accelerator |
| `gpu_rend_pct` · `gpu_tiler_pct` | % | `GPULoadMonitor` pipeline split (§ 4.9) | driver publishes no such key — both absent together |
| `net_rx_mibs` · `net_tx_mibs` | MiB/s | `NetworkLoadMonitor` | — |
| `disk_read_mibs` · `disk_write_mibs` | MiB/s | `DiskLoadMonitor` | — |
| `fan_rpm` | RPM, one entry per fan | `FanLoadMonitor` (SMC) | fanless machine |
| `battery_pct` | % | `BatteryLoadMonitor` | desktop, no battery |
| `battery_a` | A, discharge positive | `BatteryLoadMonitor` | not discharging (AC, or no current reading) |
| `battery_health_pct` · `battery_cycles` | % · int | `BatteryDiagnosticsReader` | desktop or battery service unavailable |
| `temp_c` | °C, hottest die sensor | `TemperatureLoadMonitor` (SMC) | no readable `Tp**` cluster, or every cluster parked |
| `thermal` | `nominal` · `fair` · `serious` · `critical` | `KernelThermalPressure` | the OS reports a level this build cannot name |
| `ane_w` | W | `ANELoadMonitor` (IOReport) | channel absent |

Precision follows the reader, not the field: percentages and °C carry one decimal, rates, watts and amps two, RPM none — each finer than the hardware's own resolution. The line is assembled by hand rather than by `JSONEncoder`, because the contract fixes the key order and the per-unit precision and an encoder gives neither.

**Launcher dispatch.** `snapshot` goes to the binary ahead of both the singleton guard and `compile_if_stale`, with argv unchanged (the no-arguments rule is the binary's to enforce, since it owns the usage text). The source being newer than the binary is deliberately not consulted: a reading from the previous build is still a true reading, and compiling here would put a `swiftc` race back in front of the very guard that exists to prevent one (§ 2). A missing binary is one stderr line naming `build` and exit 2.

**Headless is measured, not assumed.** The GPU (IOAccelerator), SMC and IOReport readers are kernel-side and were *expected* to answer with no WindowServer connection. `tests/qa.sh` §2a is what turns that into a measurement: it runs in the core tier, which never boots a GUI, and asserts the always-present keys are there rather than only that the JSON parses — a snapshot degrading to `{"v":1}` would otherwise pass "absent when unavailable" while telling the truth about nothing. The categorical keys are asserted the other way round: absence is a NOTE, a value outside the vocabulary is the failure.

**Headless negative space.** `snapshot` emits the full JSON snapshot line exclusively. Single-field extraction (`--query`), admission gating (`--check`), and agent tool-schema export (`--tool-spec`) are explicitly declined: rate counters require a discrete integration window (querying $N$ fields costs $N \times 200\text{ ms}$ vs. single 200 ms `snapshot | jq`), admission thresholds belong to caller orchestrators, and static schema export introduces drift without active consumers. Re-proposal requires a caller environment that demonstrably cannot pipe stdout or an external agent harness that dynamically ingests CLI tool schemas.

### 4.8 DRAM Bus Bandwidth (`BandwidthLoadMonitor`)

The one reading that shows a machine at its ceiling while every other row says it is fine. The memory
reader beside it (§ 4.2) measures **capacity and paging**; during local model inference the limit is
the **bus**, and a Mac can sit at 40% RAM with the bus saturated. The two are unrelated numbers.

**A histogram, not a counter.** The memory controller publishes, per `IOReport` state channel, the
time it spent in each bandwidth bucket. Channels are the `AMCC…RD+WR` rows of group `PMP`, subgroup
`DCS BW` — one per memory-controller die.

```
  channel " AMCC RD+WR"   states:  " 32GB/s"=1547   " 64GB/s"=111   "128GB/s"=950  ...
                                       |               |               |
                          midpoint     16              48             112     <- (prev edge + edge)/2
                                        \              |              /
                                         +-- weighted mean by residency --+   -> GB/s for this die
                                                                            (summed across dies)
```

- **The state name is the bucket's UPPER edge**, so a bucket is represented by its **midpoint** — the
  mean of its own edge and the previous one, with 0 below the first. Weighting by the edge instead
  pins an idle Mac at a flat 32 GB/s, because nearly all of its residency sits in the bottom bucket.
  Taking the midpoint from *consecutive* edges rather than assuming a fixed step also survives a chip
  that spaces its buckets differently.
- **The result is already a rate.** A residency-weighted mean of GB/s buckets is GB/s; unlike the
  ANE's joules it is **not** divided by the sample interval. Two samples are still needed — the
  histogram is differenced — so the reader warms up one tick like every other delta source.
- **Per-die means are summed, not pooled.** Each `AMCC` row is one controller; pooling their buckets
  into one mean would report a single die's rate as the whole chip's.
- **Only `AMCC` rows are read.** The group is 94 channels of 32 buckets on an M4 Max, and the
  per-agent rows beside it (`EACC`/`PACC`/`AGX`/`DISP…`) cap at the bottom bucket and cannot
  attribute a high whole-chip rate. Subscribing to the one row also keeps the sample near the ANE's
  ~3 ms rather than the group's ~10 ms (§ 4.5).
- **A silent histogram is no reading, not a zero.** Zero total residency returns `nil`, so the source
  reports unavailable rather than a confident 0.0 GB/s.

**Normalization.** Unbounded, and the ceiling differs by an order of magnitude across chip tiers, so it maps statelessly through `Tuning.logScale` (`unit = 10.0 GB/s`, `ceiling = 999.9 GB/s`). Measured on an M4 Max: **16 GB/s** idle, **46–78** under ordinary desktop work, **335** under eight threads streaming buffers far larger than cache (the histogram's residency reaching its 480 GB/s bucket).

**What is measured and not asserted.** The midpoint weighting is verified by the idle-vs-loaded pair
above, not by `tests/qa.sh`: its failure signature is an idle bus pinned near a bucket edge, which
only separates from a true reading on a machine held idle — something a QA run on a working desktop
cannot arrange. The suite asserts what it honestly can (the key's presence and a plausible range) and
says so where it stops.

> When benchmarking memory bus throughput under load, synthetic buffer copy loops must actively read destination memory back; otherwise, compiler dead-store elimination at `-O2` removes the memory writes, leaving threads spinning in CPU cache over an idle memory bus.

### 4.9 GPU Utilization & the Pipeline Split (`GPULoadMonitor`)

On Apple Silicon, primary GPU utilization is measured over the sampling window via `IOReport` (group
`GPU Stats`, subgroup `GPU Performance States`, channel `GPUPH`), computing the active residency
fraction across all non-idle P-states (`state` $\notin$ `{"OFF", "IDLE", "DOWN"}`). This avoids the
sub-millisecond point-read spikes of `IOAccelerator`'s `Device Utilization %` and matches `btop` and
`powermetrics`.

`PerformanceStatistics` is also copied from the IORegistry entry matching provider class `IOAccelerator`
(falling back to `AGXAccelerator`) to supply the Renderer/Tiler pipeline split, and serves as the
primary device utilization fallback on hardware without `GPUPH` (e.g. Intel Macs):

| Source / Key | Row clause | Meaning |
|---|---|---|
| `IOReport` `GPUPH` (fallback: `Device Utilization %`) | the GPU figure itself | drives the animation when GPU is the source |
| `Renderer Utilization %` | `· Renderer 46%` | shading and compute work |
| `Tiler Utilization %` | `· Tiler 19%` | the geometry/binning stage a tile-based GPU runs ahead of it |

- **An entry with no `Device Utilization %` is not a usable accelerator** and is skipped entirely,
  rather than counted as an idle one — which would drag the max down on a machine that has two.
- **The split comes from the winning entry**, not from an independent max per key: the three figures
  describe one accelerator's pipeline, and mixing two GPUs' halves would describe neither.
- **A missing half is an absent reading, not a zero.** The row clause is dropped and the snapshot keys
  are absent; a `0` here is a real reading and means that half of the pipeline was idle.

### 4.10 Telemetry Scope & Negative Space

The telemetry engine strictly measures whole-system unprivileged physical capacity. Proposed extensions outside this scope are governed by the following negative boundaries:

| Excluded Telemetry Area | Boundary & Canonical Owner | First-Principles Rationale & Re-Proposal Condition |
|---|---|---|
| Per-process task table (`--proc-list`) | `top`, `ps`, Activity Monitor | Violates self-throttling; Mach task walks consume 1–3% CPU, turning observer into load (§ 1). Re-propose only with a concrete user decision unanswerable by whole-machine capacity or `top`/`ps`. |
| External metric polling (custom JSON) | External monitoring tools | Dilutes kernel/Mach/IOKit/SMC core; introduces schema debt and unverified failure modes. Re-propose only with evidence that kernel hardware telemetry is fundamentally inadequate. |
| GPU & SoC package power rails | `CPULoadMonitor`, `GPULoadMonitor`, SMC temp | Energy Model channels nest arbitrarily across silicon; high collinearity with existing metrics (§ 4.5). Re-propose only with a clean, cross-generation Apple Silicon rail exposing package power without recursive channel parsing. |
| Synthetic CPU frequency throttle % | `KernelThermalPressure` discrete levels | Apple Silicon CLPC does not publish frequency caps; percentage would be fabricated (§ 5.2). Intel unverified without hardware. Re-propose with verified physical readings on Intel Macs. |
| Input-method (`SCIM_Extension`) health watch & auto-reset | `env-config` `keyboard-profile` (`status`, `reset-ime`) | Per-process actuator, not whole-machine telemetry. The symptom lives in the client↔extension XPC round trip; a hung or sync-blocked extension sleeps at 0% CPU, identical to idle, so no unprivileged reading predicts it and an automatic kill acts on a proxy. Untestable under zero-mock rules without killing the tester's IME. Re-propose with a logged dataset showing an unprivileged signal preceding user lag with usable precision, and a testable reset path without disrupting live sessions. |

---

## 5. Power Management, Occlusion & Accessibility

The engine reduces its own footprint under thermal or battery strain.

```
                                  +--------------------------+
                                  |   Environmental Event    |
                                  +------------+-------------+
                                               |
              +--------------------------------+--------------------------------+
              |                                |                                |
              v                                v                                v
   [Occlusion State Change]       [Thermal / Power / Memory]         [Reduce Motion Change]
 (NSWindow Occlusion Notif.)    (ProcessInfo / DispatchSource)      (NSWorkspace Notif.)
              |                                |                                |
              v                                v                                v
    Is Fully Occluded?              Is Under Power Pressure?             Is Reduce Motion Active?
     * Notch Coverage               * Low Power Mode                     * System Reduce Motion
     * Inactive Space               * Thermal Serious/Critical           * Display Setting
     * Display Sleep                * Memory Warning/Critical                   |
              |                                |                                |
              v                                v                                v
    Halt Game Loop (0% CPU)         Cap Speed Multiplier             syncGameLoopRunning():
    Resume when visible             at Preset Midpoint (0.5×)        Hold frame, handoff to label
```

### 5.1 Occlusion Pausing (0% CPU)

- Listens for `NSWindow.didChangeOcclusionStateNotification` on the status item window.
- When `occlusionState` does not contain `.visible` (e.g. hidden behind a MacBook notch, displaced by menu bar crowding, situated on an inactive macOS Space, or display asleep), the `CADisplayLink` / `Timer` is stopped completely.
- Frame rendering and rasterization drop to **0.0% CPU**.

### 5.2 Power & Thermal Throttling

- **Triggers:**
  - `NSProcessInfo.isLowPowerModeEnabled` (`.NSProcessInfoPowerStateDidChange`)
  - `ProcessInfo.thermalState` is `.serious` or `.critical` (`ProcessInfo.thermalStateDidChangeNotification`)
- **Action:** Speed multiplier is capped at `Tuning.constrainedSpeedCeilingFraction` ($0.5\times$ range midpoint).

**Kernel throttling is a separate fact from this self-throttling, and the menu states them separately.** `KernelThermalPressure` maps `ProcessInfo.thermalState` to a level and annotates the root *temperature* row with `· Thermal Throttling` at `.serious` / `.critical`, after the primary value (`Temperature: 72 °C · Thermal Throttling`, and after `parked` too). The sensor spread lives in `Diagnostics ▸` and is not repeated. Three constraints shape it:

- **Level only, never a percentage.** Apple Silicon manages clocks on-die via CLPC and publishes no unprivileged frequency cap: `IOPMCopyCPUPowerStatus` answers `kIOReturnNotFound` (probed on M4 Max; `pmset -g therm` agrees). Intel's `CPU_Speed_Limit` is excluded from the build: no Intel hardware is available to this project, so both the IOKit read and the row it would annotate would ship unverified — and § 4.3's claim that `Tp**` discovery spans Intel is itself untested here (`floatKey` accepts only `flt `-typed keys, so an Intel Mac may answer with a different type rather than a different name). Deriving a percentage from a discrete level would be a fabricated reading.
- **No new telemetry source, no new timer, no new sample.** It reads a property the app already observes, inline in `refreshMenuMetrics()` — so it is evaluated on that method's existing cadence (the 2s tick and `menuWillOpen`) and adds no cache, no timer of its own, and no IOKit call.
- **`.fair` does not annotate.** That is headroom narrowing, not the kernel clocking anything down.

It also closes a gap: `throttleStatusItem` is set only in the `isAutoSpeed` branch, so on a fixed `--speed-multiplier` the menu previously carried no thermal indication at all — and its wording could not simply be un-gated, since in that mode the app is not slowing anything.

**Wiring invariant.** `loadReductionReasons` and `isUnderPowerPressure` read `ProcessInfo.thermalState` directly and must never consult `KernelThermalPressure`. The type is display-only, which is what keeps its `CO_AWAKE_FORCE_THERMAL` hook an input simulator rather than a hook that moves a business decision (§ 10). `CO_AWAKE_LOG_THERMAL` prints the level, the derived gate, the row it produced and the self-throttle row's state together, so a headless test asserts the separation instead of trusting it.

### 5.3 Reduce Motion

- **System Accessibility:** Listens for `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` to observe `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`.
- **Unified Decider (`syncGameLoopRunning()`):** While system reduce motion is active, the game loop stops, holding the current frame.
- **Label Handoff:** While frozen under Reduce Motion, if the display mode is `.gif`, it automatically switches to `.value` mode temporarily so the user still receives live telemetry.

---

## 6. Status Bar Layout & Minimalist Single-Item Architecture

To align with minimalist design and eliminate dual-slot scattering and lateral jitter, co-awake uses a unified single status-item architecture.

```
                           macOS Menu Bar Item
                                    |
                                    v
                     +-----------------------------+
                     |         statusItem          |
                     |  Single Status Bar Element  |
                     +-----------------------------+
                                    |
            +-----------------------+-----------------------+
            v                       v                       v
     [.gif (Default)]        [.trace (Chart)]        [.value (Reading)]
    Runner GIF Art (Layer)   12-Bar Sparkline (Img)  Live Monospaced Text
      slotLength() pt          45 pt (+ 4 pt pad)     reserved template pt
```

### 6.1 Mutually Exclusive Display Modes (`DisplayMode`)

Only ONE representation is active at any time:
- `.gif` (Default): Shows the animated runner GIF. The CADisplayLink game loop runs.
- `.trace`: Shows the compact 12-slot monochrome sparkline chart (adaptive to dark/light appearance). The game loop is stopped (0% CPU).
- `.value`: Shows the live monospaced telemetry reading (e.g. `CPU 45%`). The game loop is stopped (0% CPU).
- **Freeze Handoff:** Under system Reduce Motion with mode set to `.gif`, the item temporarily hands off to `.value` mode so the user receives live telemetry.

```
+-----------------------------------------------------------------------------------------------------------------------+
|                                        Display Mode Architecture & Cost Matrix                                        |
+----------------+-------------------+--------------------+------------------------+------------------------------------+
| Mode           | CPU / GPU Cost    | CADisplayLink Loop | Visual Information     | Typical Engineering Scenario       |
+----------------+-------------------+--------------------+------------------------+------------------------------------+
| .gif (Default) | ~0.8% .. 1.3% CPU | Active (vsync 60Hz)| Ambient macro tempo    | Casual desk companion, macro load  |
| .trace         | ~0.1% .. 0.2% CPU | 100% STOPPED       | 24s sparkline (12 bars)| Build / compile burst diagnosis    |
| .value         | ~0.1% .. 0.2% CPU | 100% STOPPED       | Instant precise reading| Minimalist instrument reading      |
+----------------+-------------------+--------------------+------------------------+------------------------------------+
```

**Cost reduction mechanism:** In both `.trace` and `.value` modes, `syncGameLoopRunning()` stops `CADisplayLink` entirely and `updateDisplaySlot()` detaches `animationView` and `countdownLabel` from `statusItem.button.subviews` (preventing AppKit `NSStatusItem` replicant snapshot passes from dirtying layer-backed subviews during or after Screen Sharing / multi-display sessions). The application drops into a pure kernel-scheduled sleep state, waking only on the 2.0s telemetry timer for ~0.3ms to take one sample and refresh the slot image or label when changed (skipping closed-menu `NSMenuItem` selection-state rebuilds). Mode `.trace` renders a 45 pt fixed-width 12-bar mini sparkline (`Tuning.labelChartWidth`), mapping each bar to one sample tick ($12 \times 2.0\text{s} = 24\text{s}$ history window) using CoreGraphics in under 0.05 ms, and guards `button.image` replacement behind `TraceRenderSignature` (quantized half-point bar heights, appearance, tint, and countdown) so steady-state ticks trigger zero `CA::Transaction` or `NSStatusItem` replicant redraws.

### 6.2 Zero-Jitter Reservation Guarantee

1. **Fixed Template Width:** Each mode holds a constant reserved width. Mode `.value` uses `compactLabelText(..., ceiling: true)` and monospaced digits with U+2007 figure-space padding. Mode `.trace` uses fixed 45 pt plot width (`Tuning.labelChartWidth`). Mode `.gif` uses preset aspect ratio width (`slotLength()`).
2. **Keep Awake Countdown Integration:** When a windowed Keep Awake is armed (e.g., `29:58`), the countdown timer is displayed beside the active element (e.g., `[GIF]  29:58`, `[Trace]  29:58`, or `CPU 45%  29:58`). The reservation accounts for the template (`88:88` or `88:88:88`), ensuring second-by-second decrements introduce $0\text{ pt}$ lateral shift.
3. **1-Second Countdown Ticker:** A unified 1-second timer drives live countdown updates while a windowed hold is active, stopping when disarmed or expired.
4. **Occlusion Gate:** The bar branch of that ticker reads the same `statusItemOccluded` verdict the frame driver does (§5), so a hidden item costs 0 measure/relayout passes per second.

### 6.3 Click Dispatch & Modifier Routing

The status item presents `infoMenu`, but does not permanently own it. A permanently attached
`NSStatusItem.menu` makes AppKit handle the mouse-down itself and never fires the button's action —
which is the only place a modifier can be read — so the menu is attached only for the duration of a
plain click and the slot carries `handleStatusItemClick(_:)` the rest of the time.

```
                 [ Click on status item slot ]
                               |
                               v
                handleStatusItemClick(_:) reads
                   NSApp.currentEvent modifiers
                               |
            +------------------+------------------+
            |                                     |
  [ leftMouseUp + exactly Option ]         [ anything else ]
            |                                     |
            v                                     v
  toggleKeepAwakeQuick()                 presentInfoMenu(from:)
  (no menu is ever shown)                item.menu = infoMenu
            ^                            button.performClick(nil)   <- modal
            |                            item.menu = nil            <- on close
            |                                     |
            |                                     v
            |                            menuWillOpen / menuDidClose
            |                            fire unchanged (delegate is
            |                            on the menu, not the item)
            |                                     |
            +------- menu's first row <-----------+
                     (Start / Stop Keep Awake)
                               |
                               v
            armKeepAwake(with:) / disarmKeepAwake()   (§ 7.6)
```

- **Why not `popUpMenu(_:)`:** it does the same job without the attach/detach, but has been deprecated
  since macOS 11 and this build is gated warning-clean (`tests/qa.sh` § 1).
- **No re-entrancy:** `NSStatusItem` intercepts `performClick` below target/action, so the popup does not
  re-invoke `handleStatusItemClick`. The button's target/action also survives attaching and detaching
  `menu`, so there is nothing to re-wire — both verified against the real AppKit on macOS 26, not assumed
  from the widely-copied idiom, which asserts the opposite.
- **Two triggers, one path:** Option-click and the menu's first row both call `toggleKeepAwakeQuick()`.
  There is no second on/off implementation anywhere in the menu (§ 7.6).
- **Modifier exclusivity:** the toggle requires *exactly* `.option` on `leftMouseUp`. Right-click and
  Control-click stay the conventional "show me the menu" gesture and must never arm anything; Command is
  left untouched so the system keeps its own drag-to-rearrange modifier.
- **Accepted cost:** an attached `menu` opens on mouse-*down*; an action fires on mouse-*up*. The dropdown
  therefore appears on release rather than on press. This is the price of reading the modifier at all,
  and it is the same trade every status-bar app that supports modifier clicks makes.

### 6.4 Negative Space & Boundary Contracts

| Design / Feature | Decision | Why Not (Physical / Kernel / WindowServer Reality) | Protected Invariant | Re-Proposal Condition |
|---|---|---|---|---|
| **Dual-Slot Menu Bar Item (`labelItemLeft`/`Right`)** | DECLINED | WindowServer owns status-item screen placement and offers no relative group-pinning API. On saturated/notched menu bars, macOS scatters adjacent items, interleaving foreign menu items between icon and label. Furthermore, an idle length-0 item still consumes ~16 pt of system margin. | Zero scatter; zero lateral jitter; single-item minimal status bar footprint. | macOS provides an official, non-deprecated API to atomically pin and group multiple status items together. |
| **Custom Text Labels (`--label <text>`)** | DECLINED | Arbitrary user string labels introduce non-telemetry visual noise into a dedicated load-monitoring utility, requiring modal prompt dialogs, character length clamps, and complex string sanitization. | Zero non-telemetry noise; single-purpose load visualization. | An explicit multi-instance identification use case that cannot be addressed via preset choice or standard OS notifications. |
| **Left / Right Slot Position Selection** | DECLINED | Position selection was an artifact of the dual-slot model. With a single unified status item, there is no neighbor to order against. | Interface minimalism; zero redundant configuration knobs. | Multi-slot architecture is reintroduced under a verified grouping API. |
| **A separate "which source drives it" submenu beside read-only readout rows** | DECLINED — the readout row *is* the selector (§ 6.5) | The same ten-source list shown twice is two entry points for one decision. The accepted cost is a misclick: a click on a different row runs `setLoadSource`, which clears `loadHistory` (sources differ in unit — %, GB/s, RPM, °C, W — so a normalized history cannot be spliced across them), resets the sample baseline, re-derives speed and persists the new source. Clicking back does not restore the cleared trace, and the change can be invisible (fixed `--speed-multiplier`, similar load, frozen display). Bounded because the trace holds `labelChartBarCount` (12) samples at 2 s — about 24 s, rebuilt by itself — and a click on the already-selected row is a no-op (`selectLoadSource` and `setLoadSource` both guard `source != activeLoadSource`). | One action, one entry point. | The trace window grows to minutes, or any non-rebuildable accumulator (a long-window mean) is added, so a misclick stops costing "about 24 s". |
| **Sorting or hiding readout rows by live value** | DECLINED | While the menu is open, `refreshSourceListState()` rewrites titles every `loadSampleInterval` (2 s). A reorder in the same write swaps the `NSMenuItem` under the pointer for a different source; with clickable rows that is a wrong driver selection plus the history clear above. | Click targets do not move while the menu is open. | AppKit offers a native "freeze order while tracking, reorder on next open" mechanism, measured at zero displacement during tracking. |
| **Keep Awake first row as an `NSSwitch` custom view** | DECLINED | An `NSMenuItem` with a `view` leaves standard target/action dispatch and menu keyboard navigation (arrows + Return), does not close the menu on click, and needs a hand-written AX role — a second interaction model inside one menu. | Standard `NSMenuItem`s only; keyboard and VoiceOver take AppKit's default path. | macOS ships a native, non-custom-view toggle menu item API. |
| **Hiding `Runner Preset ▸` outside GIF mode** | DECLINED | `selectPreset` switches a non-GIF display back to `.gif`, so choosing a preset shows its effect at once. Hiding it costs two menu round trips (Display Mode → Runner GIF, menu closes, reopen → Runner Preset). | A preset is always discoverable and takes effect in one click. | A preset must stop implying the display mode (e.g. presets start styling the trace). |
| **Disabling the busy update row with `isEnabled = false`** | DECLINED — the row gets `action = nil` instead (§ 9.2) | `infoMenu` and its submenus keep `autoenablesItems`, so AppKit recomputes enabled state from target/action every time a menu is shown or tracked and overwrites a hand-set `isEnabled`. An action-less item is the one state automatic validation always reports as disabled, independent of timing. A global `validateMenuItem(_:)` would do it too, but it is the validation point for every self-targeted item in the menu — blast radius of the whole menu for one row. | Busy states cannot be clicked into; no app-wide validation hook. | The menu turns off `autoenablesItems`, or a second row needs phase-dependent enablement. |
| **Configurable refresh interval (`--sample-interval`, or 4s default)** | DECLINED | Steady-state background sampling reads ONLY the active driver for ~0.3 ms per tick. At 2.0 s, duty cycle is ~0.015% CPU; at 4.0 s, duty cycle is ~0.0075% CPU — the saving is ~0.008% of one core, which is invisible to battery life and sleep timers. In exchange, 4.0 s doubles tempo lag (up to 4 s delay before sprinting or idling), stretches the 12-bar trace history from 24 s to 48 s, and makes open-menu reads feel frozen. Real battery reduction is achieved by switching to `.trace` or `.value` mode, which stops the 60 Hz CADisplayLink game loop completely (0% rendering CPU). | Predictable 2s tempo agility without configuration sprawl; 0% CPU achieved through display mode or occlusion, not sluggish sampling. | A measured workload demonstrates that the 0.015% background sampling duty cycle causes measurable battery regression or sleep-wake wake-lock regressions on an idle display. |

### 6.5 Dropdown Menu Layering

The menu answers two questions at two altitudes. **The root holds what you glance at and what you do
daily** — one primary value per telemetry row, the Keep Awake switch. **The second level holds splits
and rarely changed settings.** Every row is a standard `NSMenuItem`.

```
  +--------------------------------------------------+
  | Stop Keep Awake . 29:58 left                     |  <- first row: state + toggle (§ 7.6)
  | Keep Awake For                                 > |  <- durations, release threshold
  | Mac held awake - Brave Browser and 1 other       |  <- machine sleep-hold row (§ 7.3), disabled
  |     Brave Browser (display)                      |  <- one indented row per holder, uncapped,
  |     caffeinate (idle)                            |     display-holders first, then alphabetical
  |--------------------------------------------------|
  | * CPU: 12%                                       |  <- 10 readout rows = one radio group (hover for split)
  |   Memory: 64%                                    |     click -> setLoadSource
  |   ...                                            |     unavailable source -> row hidden
  |   ANE: 0.31 W                                    |
  |   -> Slowing animation - thermal                 |  <- only while self-throttling (§ 5.2)
  |--------------------------------------------------|
  | * Runner GIF                                   > |  <- 3-option display mode radio group;
  |   Trace Chart                                    |     Runner GIF submenu holds the 10 GIF presets
  |   Live Value                                     |
  |   Indicator Bar Tint                           > |  <- shown only when a colored GIF is active
  |--------------------------------------------------|
  | * Start at Login                                 |
  |   Check for Updates...                           |  <- or "Update to vX.Y.Z..." when a newer tag is known
  |   About                                          |
  |   Exit                                        Q  |
  +--------------------------------------------------+
  ( * = selectionMarkImage dot, . = middle dot, -> = hook arrow )
```

- **Reading is selecting.** The readout rows are the driving-source radio group: `action =
  selectLoadSource(_:)`, `tag = source.rawValue`, the global `selectionMarkImage` dot as `onStateImage`,
  exactly one available source `.on`. The click goes through the unchanged `setLoadSource(_:)` — the
  same setter runtime forwarding uses (§ 8.4) — and the menu closes by AppKit default. The cost and why
  it is accepted are in § 6.4.
- **Row order is fixed** (`LoadSource.allCases`), never by value (§ 6.4): titles change every 2 s while
  the menu is open; positions never do.
- **One primary value per root row, secondary splits in hover tooltips.** Which half of the chip, which
  pipeline stage, which fan, or battery health/cycles — those secondary splits live on each root row's
  `toolTip` (`sourceTooltipText(for:)` / `breakdownText(for:)`), eliminating duplicate hardware rows.
- **`Keep Awake For ▸`** holds the duration/process window selector and, as its last row, the battery
  release threshold.
- **Who holds this Mac awake is a root answer, not a setting.** Directly under `Keep Awake For ▸`, the
  disabled machine row (`Mac held awake — …` / `Idle sleep held…` / `Nothing holding sleep`) and one
  indented, disabled row per holder (§ 7.3). Both stay standard disabled `NSMenuItem`s (`action = nil`,
  `isEnabled = false`) rendered with AppKit's standard disabled styling so they cannot be clicked;
  `machineAwakeItem` uses monospaced digits via `attributedTitle` (`title` kept for accessibility) solely
  to stop its countdown from twitching (AppKit dims disabled `NSMenuItem`s regardless of
  `NSColor.labelColor`; non-dimmed non-interactive rendering requires a custom `NSMenuItem.view`). The
  holder rows are uncapped and sized to
  `SleepAssertionMonitor.holders`: `refreshOtherAssertionRows()` retitles rows in place, inserts or
  removes only the count difference right after the machine row, and touches the menu not at all when the
  rendered titles are unchanged. Ordering is `orderedAssertionHolders` — display-holders first, then
  alphabetical — the same ordering `AwakeHold` names its holder from, so the named holder is the first
  row. `CO_AWAKE_LOG_ASSERTIONS` keeps printing the monitor's own alphabetical list.
- **Top-level Display Mode radio group (`Runner GIF ▸` · `Trace Chart` · `Live Value`):** `Runner GIF ▸`
  carries the GIF preset submenu (`makePresetsSubmenu()`); `Indicator Bar Tint ▸` appears directly below
  when a full-color GIF preset is active in `Runner GIF` mode. `Start at Login` and the single update row
  (`Check for Updates…` / `Update to vX.Y.Z…`, § 9.2) live in the bottom section alongside `About` and `Exit`.
- **Refresh cadence:** no menu-specific timer. Readouts follow `refreshMenuMetrics()` (2 s tick +
  `menuWillOpen`); the first row's countdown follows the existing 1 s ticker (§ 6.2), which runs in
  `.common` run-loop mode and therefore keeps firing while the menu is tracking.

---

---

## 7. Integrated Sleep Prevention (`SleepPreventer`) & Assertion Monitor

Sleep inhibition integrates directly into the visualizer while observing system-wide power management.

```
                                  +--------------------------+
                                  |   Arm Sleep Prevention   |
                                  +------------+-------------+
                                               |
                        +----------------------+----------------------+
                        |                                             |
            [Timed / Indefinite Window]                    [Process-Bound Window]
         --keep-awake / Menu duration selection         --keep-awake-pid / Menu process prompt
                        |                                             |
                        v                                             v
            +-----------------------+                     +-----------------------+
            | StateStore Persists:  |                     | Ephemeral Target PID  |
            | deadline in state.json|                     | (Never saved across   |
            | (resumed on restart)  |                     |  reboots or login)    |
            +-----------+-----------+                     +-----------+-----------+
                        |                                             |
                        +----------------------+----------------------+
                                               |
                                               v
                                  +--------------------------+
                                  | Evaluate Safety Release  |
                                  | (Battery & Power Check)  |
                                  +------------+-------------+
                                               |
                        +----------------------+----------------------+
                        |                                             |
             [Hardware Critical Floor]                      [Low Battery Threshold]
             Battery <= 5%                                  Battery <= threshold (default 20%)
             (Hard floor, non-overridable)                  without active user override
                        |                                             |
                        +----------------------+----------------------+
                                               |
                                               v
                                  +--------------------------+
                                  | Keep Awake Suspended     |
                                  | - caffeinate terminated  |
                                  | - User intent preserved  |
                                  | - Auto-resumes on AC/chr |
                                  +--------------------------+
                                               |
                                       (Safe Operating State)
                                               |
                                               v
                                  +--------------------------+
                                  | Spawn Child Process:     |
                                  | caffeinate -di -w <pid>  |
                                  | [-t <window_seconds>]    |
                                  +------------+-------------+
                                               |
                        +----------------------+----------------------+
                        |                                             |
             [Clock Expiry / Disarm]                       [Target Process Exits]
             Timer countdown reaches zero                  DispatchSourceProcess (.exit)
             or Stop row / Option-click                    or 2s fallback kill(target, 0)
                        |                                             |
                        +----------------------+----------------------+
                                               |
                                               v
                                  +--------------------------+
                                  | Release Hold & Teardown  |
                                  | Child process terminated |
                                  | Intent cleared / off     |
                                  +--------------------------+
```

### 7.1 Child Process Binding & Intent Separation

- **Subprocess Execution:** Spawns `/usr/bin/caffeinate -di -w <app_pid> [-t <seconds>]`.
- **Display + Idle Sleep:** Uses `-di` (preventing display and idle sleep).
- **Intent vs Running State:** `SleepPreventer` maintains `isEnabled` (user intent) separately from `isRunning` (child process active). When suspended by low battery or thermal events, intent remains set, and the child respawns automatically when conditions normalize.
- **Menu Bar Countdown Display:** Windowed assertions display a real-time seconds-resolution countdown on the active status item slot (see § 6.2).

### 7.2 Safety Floor & Configurable Thresholds

- **Configurable Battery Release:** Defaults to 20% (`Tuning.batteryLowThresholdDefault`), adjustable via CLI `--battery-threshold` or `Keep Awake For ▸ Battery Release Threshold ▸`, whose parent row carries the current value (`: 20%` / `: Never`) and a tooltip stating that the 5% release still applies — under `Never` too. The accepted range is **6%–100%** (`Tuning.batteryThresholdMin`…`batteryThresholdMax`), or `Never` / `0`; the menu offers 10 / 15 / 20 / 30% as rows plus `Custom…` for any whole percent in range. The minimum sits **above** the 5% floor on purpose, so no setting can reach it.
- **5% Hard Critical Floor:** `Tuning.batteryCriticalThreshold` (0.05). If battery drops to $\le 5\%$, all sleep assertions release immediately, overriding manual user overrides.
- **The 5% floor is not a menu setting.** No threshold row, CLI value or restored state reaches it: `Tuning.batteryThresholdMin` (6%) sits above it and `KeepAwakeSuspension.batteryCritical` is non-overridable by construction. Changing it is a change to this section, never a menu option.
- **Low Battery Override Floor:** Arming Keep Awake while already below the threshold sets `keepAwakeBatteryOverride`, honoring user intent down to the 5% hard floor. An explicit "arm anyway" override is honored strictly between the configured threshold (e.g. 20%) and 5%; it deliberately never extends below the 5% physical floor into a hard power-off.

### 7.3 System Assertion Telemetry (`SleepAssertionMonitor`)

Reads machine-wide power management state via `IOPMCopyAssertionsByProcess`:
- **Noise Filtering:** `Tuning.assertionNoiseOwners` is **two named exceptions**, `powerd` and `WindowServer` — not an is-a-daemon test. (`powerd`'s assertion is literally "Prevent sleep while display is on", so it is present whenever anyone could read the menu.) `backupd` and `sharingd` are signal and must keep showing; don't grow this list into a policy.
- **Display vs Idle Classification:** Isolates display sleep assertions (`PreventUserIdleDisplaySleep`, `NoDisplaySleepAssertion`) from idle-only assertions.
- **Machine Hold State (`AwakeHold`):** Determines if any external application is keeping the Mac awake, reporting holder name and scheduled release times in the menu.
- **Holder rows, uncapped:** every filtered holder gets its own indented root row under the machine row
  (§ 6.5) — `owner (display)`, `owner (idle ×2)`, … — with no row cap and no overflow line. The list is
  0–2 entries in practice; a cap only ever hid the holder someone opened the menu to find.
- **3-Tier Visual Indicator** (`KeepAwakeTint`, the single source for tone *and* shape, in all three
  display modes):
  1. Full Tone ($1.0\alpha$), **solid** line: App's own sleep hold running.
  2. Foreign Tone ($0.45\alpha$, `keepAwakeBarForeignAlpha`), **split** line: Mac held awake by an external process.
  3. Paused Tone ($0.22\alpha$, `keepAwakeBarPausedAlpha`), **split** line: Armed but suspended due to battery/thermal conditions.
  - No tint → no line. The split is two equal segments with a `keepAwakeBarSplitGap` break in the middle,
    so "mine, and Off releases it" reads by shape even on a small monochrome trace/value slot where 45% and
    100% alpha are easy to confuse. One geometry helper (`keepAwakeBarSegmentRects`) serves the `.gif`
    overlay layers and the `.trace`/`.value` images; it caps the gap at a third of the width so segments
    stay non-negative, and floors segment width to a half point for crisp edges. `.gif` snaps solid ↔ split
    with actions disabled and never moves the GIF's bottom reserve. The trace/value render signatures key on
    the tone, which determines the shape, so a shape change always re-renders.
  - `CO_AWAKE_LOG_AWAKE=1` prints `bar=solid|split|none` beside `tint=`, both derived from `KeepAwakeTint`.

### 7.4 Process-Bound Windows (`--keep-awake-pid`)

A window whose end is an **event** rather than a clock: the hold is released when a named process
exits. That is the shape an unattended terminal job actually has — an agent run, a long build, a
render — where a fixed duration is a guess in both directions, and the guess that ends early is the
one that costs the job.

- **Exclusive with a timed window by construction.** `KeepAwakeLaunchOption.boundPID` is a third case
  beside `.off` / `.window`, so launch precedence stays the one switch in `applyLaunchKeepAwakeState`,
  and arming either kind clears the other's state. A bound hold therefore has no deadline, spawns
  `caffeinate` with no `-t`, and renders no countdown. When both flags are given the pid wins: it is
  the more specific intent, and the one whose stopping condition the caller can point at.
- **Release is event-driven with a poll underneath.** A `DispatchSourceProcess` `.exit` watch is
  primary — it fires the instant the target exits, and it is attached to the *process*, so a recycled
  pid cannot fool it. `ProcessProbe.isAlive` (`kill(pid, 0)`, where only `ESRCH` is death) is
  re-checked on the existing 2s sample tick to cover the one case the watch cannot: a registration
  that failed outright. A zombie still answers `kill(pid, 0)` until it is reaped, so the fallback can
  only ever fire late, never early. The exit ends the **intent**, not just the child, exactly as an
  elapsed window does.
- **Never resumed after a reboot, and never baked into a login item.** Pids are recycled, so a
  restored one could bind to an unrelated process or to nothing. This needs no rule of its own in the
  restore path: a binding saves as `enabled: true` with no `deadline`, which is already the one shape
  the restore refuses (§ 8.2). It *is* forwarded across an in-app restart, which does not reboot the
  Mac — the job is still running and its pid still means what it meant a second ago.
- **The subject is named on every surface** (`Stop Keep Awake · until claude (41293) exits` on the
  first row, and `until claude (41293) exits` in the status row). An unattributable hold is the exact problem § 7.3 exists to fix, and this
  app must not become that for its own.
- **A pid is not something a user has by hand,** so the menu prompt (`Keep Awake For ▸ Until a process
  exits…`) takes a pid *or* a name, resolving a name to the newest match among the calling user's own
  processes (`ProcessProbe.newestMatch`, via `KERN_PROC_UID` + `proc_pidpath`). Newest is the right
  tie-break for the case this exists for — the job just started — and the pid it settled on is then
  shown, so a wrong guess is visible rather than silent. Same uid scope as the launcher's singleton
  guard, for the same reason: the menu bar is per-session.
- **The safety floor is untouched.** A bound hold suspends on the battery band and the 5% floor like
  any other (§ 7.2): the binding says when to stop holding, never that the floor stops applying.

### 7.5 OS Power & Multi-User Boundaries

- **Machine-Wide Sleep Semantics:** Sleep is a system-wide hardware/kernel state managed by `powerd`. A `caffeinate` assertion prevents the entire Mac from sleeping, so holds from two concurrent user sessions do not compose independently. User intent remains cleanly partitioned per user via per-account `state.json` (§ 8.2).
- **Fast User Switching GUI Isolation:** Windows and status items belonging to a background login session are invisible from the foreground session due to macOS WindowServer security boundaries. Background Keep Awake assertions deliberately persist across user switches so unattended jobs finish without interruption.
- **Unprivileged Clamshell Sleep Boundary:** Subprocess `caffeinate -di -w <pid>` cannot prevent clamshell (closed-lid) sleep on battery power. Inhibiting clamshell sleep on battery requires mutating system-wide NVRAM power settings via root-privileged `pmset disablesleep`, which violates the unprivileged execution tenet and risks leaving sleep permanently disabled on crash. Supported closed-lid operation requires Apple's standard clamshell conditions (AC power + external display).
- **Persistent-Only Notification Boundary:** State transitions (such as battery suspension) are conveyed exclusively via the status item's persistent dimmed track line (§ 7.2). Transient HUD panels and system notifications are excluded: transient panels are missed during unattended operation, and native notifications require an application bundle. Re-proposal requires an unbundled, non-obtrusive mechanism that does not miss unattended background events.

### 7.6 Quick Toggle: the First Row and Option-Click

Keep Awake has one switch with two triggers: the menu's **first row** and **Option-click** on the status
item (§ 6.3), matching the modifier-click convention of the system's own Wi-Fi and Battery items. Both
call `toggleKeepAwakeQuick()`, a thin shell over `armKeepAwake(with:)` and `disarmKeepAwake()` — the
same functions the `Keep Awake For ▸` duration rows use. That is what makes every guarantee below
inherited rather than re-argued:

- **The 5% floor still holds.** Arming routes through `updateSleepPrevention()` →
  `SleepPreventer.applyConditions(suspend:)`, and `KeepAwakeSuspension.batteryCritical` is not
  overridable by construction. No gesture can reach past it (§ 7.2).
- **The battery-override rule is unchanged.** Both triggers pass `isUserGesture: true`, so they grant the
  arm-anyway override on exactly the same condition a duration click does: only while an overridable
  suspension is actually in force.
- **Single-writer persistence holds.** Both branches end in `persistState()` (§ 8.2).
- **The window is never invented.** The toggle arms `keepAwakeSelectedDuration` as it stands, which is
  `.indefinite` unless a window is live — disarming runs `clearKeepAwakeWindow()`, which resets the
  selection to `.indefinite`. There is no separate "last duration" memory and no state added to
  `state.json`.

`disarmKeepAwake()` exists so that "off" has exactly one meaning across every surface: intent withdrawn,
any armed window dropped, any process binding released, and the arm-anyway override withdrawn with them.
There is no `Off` row; the first row is the only menu path to it.

**The first row's title is composed, not chosen.** Three independent facts can be true at once, so the
title is built segment by segment (`action · [stop condition] · [paused]`) instead of picked from a
state table where one fact would shadow another:

| Dimension | Values | Read from |
|---|---|---|
| Intent | off → `Start Keep Awake` (no further segments) / on → `Stop Keep Awake` | `sleepPreventer.isEnabled` |
| Stop condition | timed and not yet due → `29:58 left`; bound → `until claude (41293) exits`; indefinite, or past the deadline → omitted | `keepAwakeDeadline`, `keepAwakeBoundProcessLabel` |
| Hold | paused → `paused`; holding (including an honored low-battery override) → omitted | `effectiveKeepAwakeSuspension` |

So `Stop Keep Awake · 29:58 left · paused` is one row. A click on any `Stop …` form means exactly one thing,
withdraw the intent; a row that might arm *or* disarm depending on a hidden state is the ambiguity this
replaces. Why it is paused is said once, in the `Keep Awake For ▸` status row, not on the first row.
Re-confirming the low-battery override ("hold anyway") stays on the ticked duration row inside
`Keep Awake For ▸` (`grantKeepAwakeBatteryOverrideIfOffered()`).

`title` is set before `attributedTitle`, because VoiceOver reads only `title`. Monospaced digits are
applied only while a countdown ticks; otherwise `attributedTitle` is cleared so a stale countdown render
cannot keep winning.

**A paused window keeps running out.** A timed window is a wall-clock deadline: a pause kills the
`caffeinate` child (`SleepPreventer.kill()` detaches its `terminationHandler` first) but neither stops nor
extends the deadline, so nothing is left to announce expiry while paused. What happens next depends on
which way the pause ends:

- **Same process, condition clears** (charge rises, threshold lowered): `updateSleepPrevention()`
  respawns with `keepAwakeRemainingSeconds` floored at 1 s — `caffeinate -t 1`. It exits about a second
  later, its `terminationHandler` clears `isEnabled` and persists. An expired window costs at most
  ~1 s of extra hold, never an indefinite one.
- **Restart:** `applyLaunchKeepAwakeState()` restores only a deadline still in the future, so an expired
  window does not come back and nothing is spawned. A finished window must not revive in a new process.

**Known limitation:** between the deadline passing and the condition clearing, within one process, the
intent still reads on (`Stop Keep Awake · paused`, no countdown) and the menu does not say the window
has ended. The menu only renders this. Ending the intent at the deadline while paused would need the app
to own a deadline event of its own during a pause — a change to this section's lifecycle, never to a
menu refresh function. Reopen when an expired-while-paused intent is observed to mislead a user or an
agent reading `status`.

**Verification boundary:** neither trigger is machine-testable here. Injecting a modified click or
reading the first row's title needs Accessibility (TCC), and every observability hook in this project
exists precisely to avoid requiring one. Their *effects* are covered — the arm and disarm paths are the
same ones `tests/qa.sh` § 3a/§ 3f drive, and the paused / bound / expired-while-paused lifecycles are
asserted on `LOG_AWAKE` and `state.json` — but the routing of Option-click, plain click and right-click,
and the composed title, are hands-on checks in the manual walk (§ 13).

---

## 8. In-Menu Dashboard & State Persistence

### 8.1 In-Menu Readouts

Each root readout row is `usageLineText(for:)`, which returns **one primary figure** per source
(`CPU: 12%`, `Network: ↓1.2 ↑0.3 MB/s`, `Fan: 2400 RPM` — the fastest fan). It is the only formatter
for that row: the menu and `LOG_THERMAL`'s `row=` both read it, so a test cannot pass against a string
the menu never shows. Until a source's first sample it reads `<Source>: warming up...`. Which row drives
the animation is shown by the selection dot, not by text (§ 6.5).

Two root rows carry more than a number, and both exist for **honesty**:

- **`parked`** — with every cluster parked no sensor answers, so the row states `parked` rather than fabricating a temperature, and the animation runs at `0` load.
- **`· Thermal Throttling`** — the kernel is throttling the machine (§ 5.2). That is what the row is
  watched for at that moment, so it stays on the root row.

**Secondary splits live on each root row's hover tooltip** via `sourceTooltipText(for:)` / `breakdownText(for:)`
(CPU P/E, GPU Renderer/Tiler, swap used/total and swap rate, temperature sensor spread and count,
multi-fan RPM, and battery health/cycles/capacity). A tooltip split is populated only when **both** layers hold:

```
  telemetry.hasSample(source)                <- source-level: any sample at all
  AND  the reader's own field-level flag     <- per clause: hasSwapSample, hasSwapRateSample,
                                                non-nil GPU halves / CPU split, non-empty perFan
```

Both layers are needed because several readers keep their last cache on a failed read: the GPU halves,
`perFan`, and the swap byte counts all survive a failed sample. A check on value alone (non-nil,
non-zero) would show a stale split next to a root row that reads `warming up...`. The decision is made
inside `breakdownText(for:)`, so no caller can skip it. Absent clauses are omitted, never shown as zero.
These are the readers' own flags, so the menu and `snapshot` share one validity rule (§ 4.7). Their
limits are the readers' too (§ 4.1 for the CPU split). One is not visible from this layer: if
`MemoryLoadMonitor` fails at the VM-read step, it returns before touching the swap flags or their cache,
so after an earlier success those flags can still read true.

### 8.2 State Persistence (`StateStore`)

State is persisted to `~/Library/Application Support/co-awake/state.json`:

```json
// `deadline` is a Swift `Date` under JSONEncoder's default strategy: seconds since the
// 2001 reference date, NOT the Unix epoch.
{
  "version": 1,
  "keepAwake": {
    "enabled": true,
    "tint": 0,
    "deadline": 780000000.0
  },
  "settings": {
    "batteryThreshold": 0.20,
    "displayMode": "gif",
    "loadSource": "cpu",
    "preset": "horse-white"
  }
}
```

- **Fail-Silent:** Corrupt, missing, or unwritable files fall back to system defaults without surfacing dialogs.
- **Atomic Persistence:** `data.write(to:options: .atomic)` — Foundation writes a temp file and renames it into place.
- **Single-Writer Rule:** `persistState()` is the sole disk writer, assembling memory state atomically to avoid race conditions. An instance launched with `--extra` never writes `state.json` (§ 8.4), leaving the resident instance as the single writer.
- **Rename Migration:** On GUI launch only — never on the `status` path, which must stay read-only (§ 8.3) — `StateStore` moves a pre-rename `Application Support/menubar-load-runner/` directory into `co-awake/` when, and only when, the new directory is absent. Never merged, never repeated; failure stays fail-silent like everything else here.

### 8.3 The `status` Query

`snapshot` (§ 4.7) answers for the machine. It cannot answer for *this app*: a snapshot is stateless and knows no other process, so nothing could ask whether an instance was already resident or whether the Mac was being held awake and for how much longer. `status` is that question, and only that one — the readers are not on this path at all.

```
+-----------------------------------------------------------------------------------------------+
|                                    Headless Query Pathways                                    |
+---------------------------------------------------------------+-------------------------------+
| Property / Dimension          | snapshot (Hardware Telemetry) | status (Process/Hold State)   |
+---------------------------------------------------------------+-------------------------------+
| Target Entity                 | The Machine                   | The App                       |
| Query Engine                  | TelemetryCore                 | StatusReport                  |
| Backing Subsystems            | Mach, IOKit, SMC, IOReport    | ProcessProbe, StateStore      |
| Latency Profile               | ~290 ms (two-pass delta)      | < 10 ms (point probe)         |
| state.json Access             | None (neither read nor write) | Read-only (skipped if no pid) |
| Output Format                 | Single line JSON (units)      | Single line JSON (status)     |
| Unavailable Fields            | Absent keys (never null or 0) | Absent keys (never null or 0) |
| Exit Codes                    | 0: valid, 1: usage, 2: no bin | 0: answered, 1: usage, 2: no  |
+---------------------------------------------------------------+-------------------------------+
```

```
                     +---------------------------------------+
                     |         $ co-awake status         |
                     +-------------------+-------------------+
                                         |
                                         v
                     +---------------------------------------+
                     | ProcessProbe.newestMatch(execName)    |
                     | Mach / KERN_PROC_UID, uid == getuid() |
                     +-------------------+-------------------+
                                         |
                        +----------------+----------------+
                        |                                 |
                   No match found                    Instance found (PID)
                        |                                 |
                        v                                 v
          +----------------------------+    +----------------------------+
          | StateStore.load() SKIPPED  |    | StateStore.load()          |
          | (avoid stale intent drift) |    | Read-only state.json       |
          +-------------+--------------+    +-------------+--------------+
                        |                                 |
                        v                                 v
          +----------------------------+    +----------------------------+
          | Emit JSON:                 |    | Check keepAwake.enabled:   |
          | {"running":false}          |    | - If true: active: true    |
          |                            |    |   + remaining_s if window  |
          | Exit 0                     |    | - If false: omit key       |
          +----------------------------+    +-------------+--------------+
                                                          |
                                                          v
                                            +----------------------------+
                                            | Emit JSON:                 |
                                            | {"running":true,"pid":N,   |
                                            |  "keep_awake":{...}}       |
                                            | Exit 0                     |
                                            +----------------------------+
```

**Sources.** `StatusReport` reads two things and writes neither: the process table, through `ProcessProbe.newestMatch`, and the state file, through `StateStore.load()`. The probe's needle is the running binary's **own executable name** rather than a hardcoded literal. The question is whether a second copy of *this* binary is up, which is also what makes a test build answer for the instances a test started instead of for the one installed on the machine. `newestMatch` already scopes to the calling uid — the same boundary as the launcher's singleton guard (§ 2) — and skips the caller's own pid.

**Interface.**

| Property | Contract |
|---|---|
| Argument form | `status` **takes no arguments**, sharing one rule (and one refusal) with `snapshot` and `presets` in `Config.parse()`, so a query verb cannot drift into a second spelling of it |
| Output | Exactly one line on stdout, a JSON object, newline-terminated. `{"running":false}`, or `{"running":true,"pid":1598,"keep_awake":{"active":true,"remaining_s":3540}}` |
| Absent keys | `keep_awake` appears only with a live instance; `remaining_s` only for a timed window. Never a `null`, never a `0` standing in for "no hold" — the same rule as the snapshot schema |
| Side effects | None. No `NSApplication`, no reader, no `caffeinate`, no update check, no compile, and the state file is opened read-only |
| Exit | `0` the question was answered, **including when nothing is resident** · `1` usage error (stderr, stdout empty). Exit codes say whether it answered, never what the answer was |

**Why the hold is reported only beside a live instance.** `keepAwake.enabled` is intent and survives the process that wrote it (§ 8.2), so with nobody up the state file describes the last session. Publishing it then would be a claim about a hold nothing is holding, which is why the probe runs first and the file is read only after it finds someone.

**What it deliberately does not report**, each because the honest answer is unavailable rather than merely unimplemented:

| Not reported | Why |
|---|---|
| `preset` · `load_source` | `Restarter.appArguments` rebuilds argv on the **restart** path only, so a preset or source changed from the menu is not in a running instance's argv until it restarts. Reading argv would report a value that was true at launch and is not true now |
| The pid a `--keep-awake-pid` hold is bound to | That binding never reaches the state file by design (pids are recycled — § 7.4), so it is not visible across processes. The hold still reports `active`, with `remaining_s` absent |
| Which of two same-named processes is the GUI one | A concurrent `snapshot` or `status` of the same binary is indistinguishable by executable name. Both really are this app, the window is sub-second, and closing it would mean reading every candidate's argv — accepted and recorded rather than paid for |

**Launcher dispatch.** Handled by the same pre-guard, pre-compile dispatch as `snapshot` (§ 4.7), for the same reasons and with the same exit 2 for a binary that has not been built.

**Verification.** `tests/qa.sh` §2b covers the core tier — the no-instance answer, exclusivity, and the untouched state file — and is deterministic even with a developer's own app running, because `$BIN` is a check build and the needle is the binary's own name. §3j covers the live half against a real instance: the pid matches the one the script started, a 30m window reports a remainder inside its bounds, an indefinite hold reports `active` with no `remaining_s`, and — after that instance exits with `enabled: true` still on disk — the query returns `{"running":false}` rather than the stale intent.

### 8.4 Idempotent `start` & Runtime Intent Forwarding

`start` — the default verb — leaves exactly one resident instance carrying the requested settings, whether or not one was already up. With nobody resident it launches; with an instance resident it forwards the settings to that instance and exits. A caller never has to ask `status` first and choose a verb from the answer, and a person who re-runs the command they launched with changes the running app instead of meeting "already running".

```
        $ co-awake --display value --keep-awake 2h
                             |
                             v
        +------------------------------------------+
        | launcher: pgrep finds an instance        |
        | binary start, CO_AWAKE_FORWARD_ONLY=1|
        +--------------------+---------------------+
                             |
                             v
        +------------------------------------------+
        | IntentForwarder                          |
        | target = ProcessProbe.oldestMatch        |
        | launch-only flag given?  -> exit 1       |
        | validate every setting   -> exit 1       |
        | spool intents/<ns>-<pid>.json (rename)   |
        | kill -USR1 <target>                      |
        | {"action":"forwarded","pid":N}, exit 0   |
        +--------------------+---------------------+
                             | SIGUSR1
                             v
        +------------------------------------------+
        | resident CoAwakeApp                  |
        | DispatchSource -> drainRuntimeIntents    |
        | take each file (rename out), send order  |
        | apply through the menu's own setters     |
        | persistState()                           |
        +------------------------------------------+
```

| Module / Boundary | Owns | Not its business |
|---|---|---|
| Launcher | Dispatch; for `start`, the singleton guard and then either the forward hand-off or `compile_if_stale` + detach; refusing `--foreground` while an instance is resident | Parsing or validating a setting — the binary owns every flag's meaning |
| `IntentForwarder` (binary) | Picking the target, validating every setting, spooling one file, the signal, the one-line reply | Applying anything, and `state.json` — the single writer stays `persistState()` (§ 8.2) |
| Resident `CoAwakeApp` | Draining the spool in send order through the setters the menu uses, then `persistState()` | Syntax — the forwarder refused bad input before anything was sent |

**Interface.**

| Property | Contract |
|---|---|
| Reply | One line on stdout: `{"action":"started","pid":N,"log":"<path>"}` (launcher, detached) · `{"action":"forwarded","pid":N}` · `{"action":"unchanged","pid":N}` (resident, no settings given). No line with `--foreground` — stdout then belongs to the app |
| Exit | `0` started, forwarded or unchanged · `1` usage error, a refused value, or a launch-only flag while resident · `2` resident but no binary to reach it with (launcher) · `3` private between launcher and binary: the forward-only run found nobody left, and the launcher launches instead |
| Settings vs launch-only | Settings (`--preset`, `--display`, `--load-source`, `--keep-awake`, `--keep-awake-pid`, `--battery-threshold`) apply at launch or live. A launch-only flag (`--speed-multiplier`, `--show-all-sources`, `--no-update-check`, `--foreground`) while resident is exit 1 and nothing in the same call is applied — all or nothing, so `forwarded` never reports a half-done request. `--extra` skips the resident check and always launches |
| Environment | Flag over env, on both paths. Only settings that were given are forwarded, never defaults. Launch-only env (`CO_AWAKE_SHOW_ALL`, `CO_AWAKE_UPDATE_CHECK`) is read at launch only |
| `forwarded` means sent | The signal is one-way. The one check only the instance can make — whether this Mac can read the requested source — happens after the reply; a refusal there is a stderr line in the instance's log, and the current source stays |

**Strict forward, forgiving launch.** Both paths use the same parsers with opposite failure policies. A launch degrades a bad value to a default (unknown source → cpu, bad window → off, bad threshold → 20%), because its argv may be baked into a login item, and a failed launch there costs the user the app with nobody watching. A forward loses nothing by refusing: the instance stays exactly as it was, and the caller — who is watching — is told at once. A GIF path is made absolute against the caller's working directory before it is sent, because the resident process has its own.

**A spool, not one shared file.** Each forward writes its own file into `intents/` beside `state.json`, named by its send time in zero-padded nanoseconds (lexical order is send order), under a dot-name and then `rename(2)`'d in. One shared file would need a read-merge-write between concurrent forwarders, and a lock across processes is exactly what a daemon-free path lacks: three concurrent forwards against one merged file lost fields in 5 of 6 measured runs (2026-09-30). The resident takes each file by renaming it out of the spool *before* reading it, since a read followed by a delete loses a file written between the two.

**`SIGUSR1` before anyone is listening.** The signal's default action terminates the process. Every entry path sets it to ignored as its first statement, so a process picked as the target while it is still booting — or one that is not a GUI at all — survives. The GUI drains the spool as soon as its dispatch source is live, so a forward that arrived during boot is applied, not lost. A file sent before the receiving process started (`sentAt` against `ProcessProbe.startTime`) was meant for an instance that has exited, and is discarded rather than applied to its successor.

**Target: the oldest instance.** `ProcessProbe.oldestMatch` on the binary's own executable name, uid-scoped like the guard. The transient processes of the same binary — a concurrent `status` or `snapshot`, or another `start` about to forward — are always younger than the menu-bar instance, where the newest match would pick exactly those.

**An `--extra` instance is never the target.** It installs no `SIGUSR1` handler and never drains the spool (both belong to the single writer), so a forward to it would reply `forwarded` and be dropped. Candidates whose argv (`KERN_PROCARGS2`, unprivileged for the user's own processes) carries `--extra` are skipped before the oldest-wins tie-break. With only extras up, nobody is resident: the binary launches, or under `CO_AWAKE_FORWARD_ONLY=1` exits 3 and the launcher launches. Reopen when an extra instance must accept live settings.

| Not covered | Why not | Protected invariant | Reopen when |
|---|---|---|---|
| Acknowledgement from the instance | A reply needs a second channel plus a caller-side timeout, or a socket. The only refusal left after sending is source availability, which `snapshot` already answers (the key is absent) | No listener, nothing left behind when a process dies | A caller must act on whether a live change landed, and `status` / `snapshot` cannot tell it |
| Live `--speed-multiplier` / `--show-all-sources` | Both are menu-toggleable, but forwarding them widens the settings table for no caller that needs it; launch-only keeps one rule | One entry per setting, no partial apply | A script must change either without a restart |
| A `stop` verb | `status` supplies the pid; the menu's Exit and `kill <pid>` cover it | Subtract before adding | An agent must release the app itself, not only Keep Awake |
| Two `start`s in the same instant with nothing resident | Both pass the guard and both launch — the same window the guard always had, a few ms between `pgrep` and the new process appearing. Closing it needs a lock held across exec, which the daemon-free path does not have | Guard before compile | Observed in practice |
| The launcher/binary race (exit 3) under test | Hitting the window on purpose needs a hook that delays the binary between the launcher's `pgrep` and its own probe — a hook that changes behaviour under test | No behaviour-changing test hooks | — |

**Verification.** `tests/qa.sh` §2: each retired spelling is refused with its replacement, and the forward-only run with nobody resident exits 3. §3k against a live check-build instance: a setting reaches the instance's own state file; a bare `start` is `unchanged` with one process; a launch-only flag leaves the state file byte-identical; a bad value spools nothing; three concurrent forwards all land; a forward into a booting instance is applied and the instance survives; with only an `--extra` instance up, a forward-only run exits 3 and spools nothing. §6: a second launcher `start` forwards without compiling, and `--foreground` is refused.

---

## 9. Preset Registry & Self-Updating

### 9.1 Data-Driven Presets (`gifs/presets.json`)

Built-in preset identities are decoupled from Swift code into `gifs/presets.json`:

```json
{
  "defaultPreset": "horse-white",
  "presets": [
    {
      "key": "horse-white",
      "menuTitle": "Horse (White)",
      "file": "running-horse-white.gif",
      "speed": {
        "min": 0.45,
        "max": 2.30
      }
    }
  ]
}
```

At launch, `JSONDecoder` hydrates `allPresets: [PresetDescriptor]`, determining menu items, keywords, and speed curves dynamically.

- **Unknown or removed keywords: lenient at cold start, strict on forward.** A bareword that is not in the
  manifest (e.g. a removed keyword still in `state.json` or a LaunchAgent's argv) falls back to
  `defaultPreset` with a stderr warning naming `awake presets`, and the next `persistState()` overwrites
  it. A cold start is unattended, so a fatal dialog would have no one to dismiss it and the menu bar
  would just stay empty. A forwarded `--preset` is a command just typed, so it is checked before
  anything is spooled: exit 1, naming `awake presets`, and the resident instance is untouched. A **path**
  (contains `/` or ends in `.gif`) names a concrete file and is never downgraded. A missing file takes
  the `GIF file not found` path through `showStartupErrorAndQuit()` (exit 0, `tests/qa.sh` § 4).

| Proposal | Decision | Why Not | Protected Invariant | Re-Proposal Condition |
|---|---|---|---|---|
| Compatibility aliases mapping removed keywords to surviving presets | DECLINED | An alias is a second entry point, and it splits `presets` output (the valid set) from the keys actually accepted. The cold-start fallback already keeps unattended launches alive. | `presets` output is exactly the set of valid keys; no aliases. | A surviving caller cannot migrate its argv, and unattended launches are broken by the cold-start fallback. |

- **Preset Sourcing Boundary:** Presets are data-driven via `gifs/presets.json` or supplied as a GIF path (`--preset /path/to.gif`). `PresetRegistry` is the one reader of the manifest, shared by the GUI, the `presets` command and the forward path's `--preset` check, and the help lists no preset — the manifest is the list. In-app community asset stores, remote downloaders, and dynamic runtime preset import are excluded to preserve local auditability, offline operation, and the self-contained dotfile philosophy.

### 9.2 Git-Native In-App Update Engine

- **Update Probe (`UpdateChecker`):** Executes `git ls-remote --tags --refs origin 'v*'` against the origin remote, comparing the highest strict three-component SemVer against `AppInfo.version`.
- **Precompile Before Restart (`Builder`):** On user confirmation, runs `git pull --ff-only` followed by `co-awake build`.
- **Supervisor-Preserving Relaunch (`Restarter`):** Dispatches a detached `/bin/sh` script waiting for the old process PID to terminate, then relaunches via either `launchctl kickstart` (for LaunchAgent jobs, which supervise the compiled `CoAwake` Mach-O binary directly with `CO_AWAKE_LAUNCHER`, `CO_AWAKE_LAUNCH_MODE=attached`, and `CO_AWAKE_BIN_NAME=awake` in `EnvironmentVariables`, logging to `~/Library/Logs/co-awake.log`) or the original launcher command line.
- **One update row, phase-driven** (`Settings ▸`). `refreshUpdateStatus()` rewrites the same item's
  `title`, `action` and `target` on every phase change and clears `attributedTitle`:

  | Phase | Title | Action |
  |---|---|---|
  | `.checking` | `Checking for Updates…` | nil (disabled) |
  | `.building(v)` | `Building vX.Y.Z…` | nil (disabled) |
  | `.idle`, newer tag known | `Update to vX.Y.Z…` | `promptSelfUpdate` |
  | `.idle`, otherwise | `Check for Updates…` | `checkForUpdates` |
  | not a git checkout | row hidden | — |

  A busy row is disabled by having **no action**, not by `isEnabled` (§ 6.4). Behind it,
  `promptSelfUpdate()` refuses unless `updatePhase` is `.idle`, the same guard `startUpdateProbe` has.
  Together they close a click that lands in the same run-loop turn as a phase change. When a newer tag
  is known, the root row reads `Settings · Update available`. That is the only promotion: no icon, no
  pop-up.
- **Accepted cost: no re-check once a newer tag is known.** The row offers `Update to vX.Y.Z…` instead of
  `Check for Updates…`, so a tag published later is not shown until the next launch probe. The update
  still lands current code, because `git pull --ff-only` pulls the remote as it is now. The
  `Building vX.Y.Z…` title shows the tag known when the prompt was confirmed (`latestKnownVersion`),
  which can be older than what the pull fetched (from the code path; not measured).
- **Update Frequency Boundary:** Update checks execute strictly on launch (`UpdateChecker`) and on user demand via the menu. Background periodic polling timers are excluded to avoid unnecessary network activity and timer lifecycle debt.

---

## 10. Key Invariants & System Guardrails

| Subsystem | Hard Invariant | Architectural Rationale |
|---|---|---|
| **Process Model** | One resident instance per UID (`pgrep -U`); a second `start` forwards to it | Prevents duplicate menu bar status items across repeated launches while supporting Fast User Switching; `--extra` is the only way to a second instance (§ 8.4). |
| **SMC Access** | Exactly one `io_connect_t` instance | `SMCClient.shared` holds process-lifetime connection without opening redundant kernel handles. |
| **Private API** | `IOReport` bound only by `dlopen`/`dlsym`, never linked | The one unheadered API in the build. Runtime binding keeps the zero-dependency single-file compile intact and makes every absence (dylib, symbol, group, rail) a clean `isAvailable == false` instead of a launch failure (§ 4.5). |
| **Sleep Assertion** | Hard 5% critical battery floor | Sleep assertions unconditionally terminate at $\le 5\%$ battery, protecting laptop hardware from deep discharge (§ 7.2). |
| **Clamshell Sleep** | Unprivileged sleep inhibition | Uses PID-bound `caffeinate -di -w <pid>`; never mutates system-wide NVRAM sleep policy via `pmset` (§ 7.5). |
| **Menu Layout** | Static slot width reservation | Status items must never resize based on live data values to guarantee zero layout jitter on the menu bar (§ 6.1). WindowServer owns ultimate placement under congestion (§ 6.2). |
| **Game Loop** | Occlusion stops driver completely | Full occlusion (notch, inactive space, display off) must reduce render CPU utilization to exactly 0.0%. |
| **State File** | Single-writer centralized save | `persistState()` is the only function permitted to write `state.json`, eliminating partial block overwrites. |
| **Headless Paths** | `snapshot`, `status` and `presets` write nothing and hold nothing | Side-effect freedom is what makes them safe beside a live instance and in parallel with themselves; it is also why all three are exempt from the singleton guard and the compile (§ 4.7, § 8.3). `status` reads `state.json` and must never write it — a query cannot be allowed to disturb the instance it asks about. |
| **Telemetry Core** | Physical units out, no display concepts in | `TelemetryCore` never returns a 0..1 driver value from `snapshot()` and never reads AppKit, Keep Awake or `state.json`, so one set of readers serves both entry paths without either defining the other (§ 4.7). |

---

## 11. Tuning & Parameter Reference

Comprehensive reference of values defined in `Tuning`:

| Constant Name | Value | Unit | Functional Role |
|---|---|---|---|
| `loadSampleInterval` | `2.0` | Seconds | Telemetry sampling and dashboard refresh period (not configurable; keeps 2s tempo agility, ~0.015% CPU duty cycle — § 6.4) |
| `snapshotWindow` | `0.2` | Seconds | Delta window between the two samples `snapshot` takes; the snapshot's whole latency budget (§ 4.7) |
| `constrainedSpeedCeilingFraction` | `0.5` | Fraction | Animation speed cap under thermal/Low Power Mode pressure |
| `maxFrameAdvanceDelta` | `1.0` | Seconds | Threshold to trigger game loop clock resync after sleep/pause |
| `temperatureCeilingCelsius` | `100.0` | °C | Upper anchor for die temperature speed mapping (0…100 °C) |
| `networkScaleUnitBytesPerSec` | `0.1` | MiB/s | Log-scale unit anchor for network throughput |
| `diskScaleUnitBytesPerSec` | `1.0` | MiB/s | Log-scale unit anchor for disk throughput |
| `aneScaleUnitWatts` | `0.1` | Watts | Log-scale unit anchor for Neural Engine power |
| `bandwidthScaleUnitGBps` | `10.0` | GB/s | Log-scale unit anchor for DRAM bus bandwidth |
| `labelRateCeiling` | `999.9` | MiB/s | Log-scale ceiling and reserved label width for network throughput |
| `labelDiskCeiling` | `9999.0` | MiB/s | Log-scale ceiling and reserved label width for disk throughput |
| `labelWattCeiling` | `9.9` | Watts | Log-scale ceiling and reserved label width for the `ANE` readout |
| `labelBandwidthCeiling` | `999.9` | GB/s | Log-scale ceiling and reserved label width for the `BW` readout |
| `batteryLowThresholdDefault` | `0.20` | Fraction | Default battery release point for Keep Awake (20%) |
| `batteryCriticalThreshold` | `0.05` | Fraction | Hard safety release floor for Keep Awake (5%) |
| `keepAwakeBarForeignAlpha` | `0.45` | Alpha | Opacity of track line when machine is held awake externally |
| `keepAwakeBarPausedAlpha` | `0.22` | Alpha | Opacity of track line when Keep Awake is armed but suspended |
| `keepAwakeBarSplitGap` | `3.0` | pt | Middle break of the split (foreign/paused) track line; capped at a third of the line width |
| `labelSlotPadding` | `4.0` | Points | Slack padding added to reserved status item label widths |
| `labelChartWidth` | `45.0` | Points | Fixed plot width for the menu bar trace chart (sparkline) |
| `labelChartHeight` | `14.0` | Points | Plot height for the menu bar trace chart |
| `labelChartBarCount` | `12` | Count | Number of visible bar slots (and sample history capacity) in status bar trace chart |
| `labelChartBarWidth` | `2.6` | Points | Width of individual rounded pill bars in status bar trace chart |
| `keepAwakeDurations` | `1800 / 3600 / 7200 / 14400 / 28800` | Seconds | Timed rows in `Keep Awake For ▸`, listed before `Until turned off` (§ 7.6) |
| `keepAwakeMaxHours` · `keepAwakeMaxMinutes` | `24` · `59` | h · min | Upper bound of `Custom…` and of `--keep-awake` |
| `batteryThresholdRows` | `0.10 / 0.15 / 0.20 / 0.30` | Fraction | Rows of `Battery Release Threshold ▸` (§ 7.2) |
| `batteryThresholdOff` | `0.0` | Fraction | `Never`: no threshold release; the 5% floor still applies. CLI accepts `off` / `never` / `none` / `no` / `0` |
| `batteryThresholdMin` · `batteryThresholdMax` | `0.06` · `1.0` | Fraction | Custom threshold range; the minimum sits above the 5% floor |
| `menuSelectionMarkCapHeightFraction` | `0.6` | Cap-height fraction | Size of the selection dot used by every radio group, including the readout rows (§ 6.5) |

`AppInfo.version` (read from root `VERSION` at startup) is the version baseline the update probe compares
against (§ 13). `gifs/presets.json` `defaultPreset` (`horse-white`) is
the cold-start fallback for an unknown preset keyword (§ 9.1).

### 11.2 Command-Line Interface (CLI) Parameters

The first argument is a verb; omitted, or a flag, means `start`. Settings apply at launch or live (§ 8.4); launch-only flags are refused while an instance is resident.

| Parameter | Default | Domain / Format | Functional Role | Location |
|---|---|---|---|---|
| `start` | default verb | Verb + settings + launch-only flags | Launches, or forwards the settings to the resident instance; one JSON reply (§ 8.4) | launcher & binary |
| `status` | — | Verb, no arguments | One JSON line: is an instance resident, and its Keep Awake hold (§ 8.3) | launcher & binary |
| `snapshot` | — | Verb, no arguments | One JSON line of every hardware reading in physical units (§ 4.7) | launcher & binary |
| `presets` | — | Verb, no arguments | One JSON line: `default` and each built-in preset's `key` and `title`, in manifest order (§ 9.1) | launcher & binary |
| `build` | — | Verb, no arguments | Compiles if the source is newer, atomic rename, launches nothing; exit 0/1 (§ 2) | launcher only |
| `--preset <key\|path>` | saved, else `defaultPreset` | Built-in key (see `presets`) or `.gif` path | Setting: the runner animation. Unknown key: cold start falls back to `defaultPreset` with a warning; forward exits 1 (§ 9.1) | binary |
| `--display <mode>` | `gif` (or saved) | `gif` · `trace` · `value` | Setting: status-bar representation (§ 6) | binary |
| `--load-source <src>` | `cpu` (or saved) | `cpu` · `memory` · `gpu` · `network` · `disk` · `fan` · `battery` · `temperature` · `ane` · `bandwidth` | Setting: the reader driving the animation (§ 4) | binary |
| `--keep-awake <dur>` | `off` (or saved window) | `off` · `on` · `<dur>` (`30m`, `2h`, `1h30m`; ≤ 24h) | Setting: sleep prevention until off or until the window expires (§ 7.1) | binary |
| `--keep-awake-pid <pid>`| off | Running process pid; wins over `--keep-awake` | Setting: sleep prevention bound to that process's lifetime (§ 7.4) | binary |
| `--battery-threshold <x>`| `20` (or saved) | Whole % (`6`–`100`) or `off`/`0` | Setting: charge where Keep Awake releases on battery; the 5% floor is fixed (§ 7.2) | binary |
| `--speed-multiplier <x>` | auto-speed | Positive float | Launch-only: fixed playback speed instead of load-driven | binary |
| `--show-all-sources` | off | Flag | Launch-only: samples every reader even while the menu is closed | binary |
| `--no-update-check` | off | Flag | Launch-only: no release-tag probe at launch (§ 9.2) | binary |
| `--foreground` | detached | Flag | Launch-only: stays attached to the shell instead of nohup detach | launcher |
| `--extra` | off | Flag | Skips resident check: launches another instance; that instance never writes `state.json` (§ 8.2) | launcher & binary |
| `-h` / `--help` | — | Flag, any position | The one help text, generated by the binary; lists no preset | binary (launcher execs it) |

*No-arguments invariant:* `status`, `snapshot` and `presets` take nothing; any companion argument is exit 1 with stdout left empty. Retired spellings (`set`, `--once`, `--status`, `--precompile`, `--label`, `--no-detach`, `--detach`, a bare preset word, `CO_AWAKE_PATH`, `CO_AWAKE_LABEL`) are exit 1 with the replacement named.

*Retiring a spelling:* a login item's argv lives in two places, the plist on disk and the copy launchd loaded at `bootstrap`. `kickstart` (the self-update relaunch, § 9.2) replays the loaded copy, never the file, so a plist rewritten without a reload changes nothing until logout. A release that starts refusing a spelling therefore has one precondition: on every known install, `launchctl print gui/<uid>/com.binle.coawake` shows argv the new grammar accepts. The file and the running process prove nothing, because a hand-started instance can run new-form argv while launchd still holds the old. Login items move to a new grammar only through `scripts/install-login-item.sh`, which writes the plist via builtin `printf` only when content changes and always pairs the registration with `bootout` + `bootstrap`. The release before the refusal keeps reading the old form, because the new binary has to start from whatever launchd replays.

*Declined: rewriting the login item on every self-update.* It cannot replace that bridge. The process running the update predates the new grammar, so it can only bake in its own spellings, and the new binary still has to parse the old argv to come up at all. It would also turn the login item's argv, which is chosen once at Start at Login, into whatever the menu last held, and the update would have to `bootout` its own job, so a detached helper would have to finish the restart. Reopen if a grammar change has to reach installs that cannot run the installer, or if the login item stops baking settings into argv.

### 11.3 Environment Variables & Test / Observability Hooks

| Variable Name | Type / Values | Default | Subsystem & Behavioral Role |
|---|---|---|---|
| `CO_AWAKE_PRESET` | Preset key or GIF path | unset | Same as `--preset`; the flag wins |
| `CO_AWAKE_LOAD_SOURCE` | Source enum | `cpu` | Sets active telemetry monitor driving animation |
| `CO_AWAKE_DISPLAY` | Mode | `gif` | Sets default status bar display mode |
| `CO_AWAKE_KEEP_AWAKE` | Duration string | `off` | Sets startup Keep Awake hold duration |
| `CO_AWAKE_KEEP_AWAKE_PID` | Integer PID | unset | Sets process-bound Keep Awake hold |
| `CO_AWAKE_BATTERY_THRESHOLD`| Percentage string | `20` | Sets battery release threshold |
| `CO_AWAKE_UPDATE_CHECK` | `0` or `1` | `1` | Toggles launch-time update check |
| `CO_AWAKE_LOG_FILE` | Path string | `~/Library/Logs/co-awake.log` | Detached execution and restart output log path |
| `CO_AWAKE_BIN_NAME` | String | `CoAwake` | Binary name override for process matching |
| `CO_AWAKE_FORWARD_ONLY` | `1` | unset | Launcher → binary protocol, not a user setting: forward only, and exit 3 when nobody is resident (§ 8.4) |
| `CO_AWAKE_EXIT_AFTER` | Seconds (float) | unset | Test hook: cleanly terminates app (exit 0) after duration |
| `CO_AWAKE_FORCE_UNAVAILABLE` | Comma-separated sources | unset | Test hook: forces named telemetry sources unavailable |
| `CO_AWAKE_FORCE_BATTERY` | `pct[:battery\|:ac]` | unset | Test hook: simulates battery charge level and power source (§ 4.6) |
| `CO_AWAKE_FORCE_THERMAL` | `nominal\|fair\|serious\|critical` | unset | Test hook: simulates kernel thermal pressure level (display-only, § 5.2) |
| `CO_AWAKE_STATE_FILE` | Path string | `~/Library/.../state.json` | Test hook: overrides state persistence file location |
| `CO_AWAKE_LOG_SLOTS` | `1` | unset | Observability: logs status item screen coordinates and widths |
| `CO_AWAKE_LOG_ASSERTIONS` | `1` | unset | Observability: logs external power assertion telemetry |
| `CO_AWAKE_LOG_AWAKE` | `1` | unset | Observability: logs sleep inhibition decider states |
| `CO_AWAKE_LOG_ANIMATION` | `1` | unset | Observability: logs animation loop tick deltas and freeze state |
| `CO_AWAKE_LOG_BATTERY_DIAGNOSTICS` | `1` | unset | Observability: logs static battery health diagnostics on menu open |
| `CO_AWAKE_LOG_THERMAL` | `1` | unset | Observability: logs thermal pressure level and display annotation |

---

## 12. Capability Lineage (As-Shipped)

How the current architecture was reached. Each stage is complete and in the binary today; this section
exists so an implementer can see *why* a subsystem has the shape it has, without reading the release
history. Forward-looking candidates live in `docs/ROADMAP.md`, never here.

One line: a load *visualizer* that earns each new capability through unprivileged reads and
self-restraint — it only ever reads the system, and the only thing it throttles is itself.

| Stage | What landed | What it established |
|---|---|---|
| **v1.0** — the thesis | A GIF whose playback speed *is* the load readout: five unprivileged readers (CPU / memory / GPU / network / disk), btop-style adaptive scaling for unbounded rates, self-throttle under power/thermal/memory pressure | One source file, no bundle, no Xcode (§ 1, § 2). The read-only + self-throttle tenet everything since is measured against |
| **v1.6** — distribution without a bundle | MIT license, one-line installer, git-checkout self-update | The standing decision every later one leans on — no `.app`, no notarization, so the update engine is git-native (§ 9.2) and the interface stays CLI-first |
| **v1.8 → v1.13** — the first *action*: Keep Awake | From a checkbox spawning `caffeinate` to the intent/running split, timed windows, persistence across relaunches, and battery/thermal release | The visualizer learned to hold state responsibly: intent vs. running state (§ 7.1), the safety floor (§ 7.2), and single-writer persistence (§ 8.2) |
| **v1.10 → v1.16** — the second slot | The live-value label as its own status item: reserved width, figure-space padding, the no-jitter guarantee | The dual-slot layout model and the jitter-free contract (§ 6, § 6.1, § 6.2); the dropdown becomes a live dashboard (§ 8) |
| **v1.17 → v1.19** — from *our* hold to *the machine's* | Other sleep assertions, the machine-hold row, brightness-tracks-the-hold tint | Report the whole truth about sleep, not just this app's part of it (§ 7.3); the submenu's subject-grouped layout |
| **v1.20** — the sensor tier | A shared `SMCClient` opened fan, then die temperature | The family of hardware readings the app can keep growing through without privileges (§ 4.3) |
| **v1.21 → v1.22** — restart cost, and standing still | Build-before-restart in the update path; Freeze Animation honoring Reduce Motion | The compile moved out of the window where the app is gone (§ 9.2); a single stop/start decider total over occlusion + freeze (§ 5.1, § 5.3) |
| **v1.23** — a hold that isn't a guess | Keep Awake bound to a process instead of a clock; the timed window counting down on the menu bar itself | A hold can take its end condition from the job rather than from a guessed duration (§ 7.4); the countdown became a glance, under the same occlusion gate the animation obeys (§ 6.2) |
| **v1.24** — the gesture, and the battery's own history | Option-click on any slot toggles Keep Awake without the menu; the dropdown reports battery health, cycle count and capacity | The first action reachable without opening anything — routed *through* the submenu's own arm/disarm so the 5% floor and the override rule cannot drift from it (§ 6.3, § 7.6); the first reading the app does not poll at all, gated entirely on menu open (§ 4.6) |
| **v1.25.0** — the kernel's throttle vs our throttle | Temperature row annotates `· Thermal Throttling` on `.serious`/`.critical` pressure | Clear separation between what the kernel does to the machine (display-only) and what this app does about it (self-throttling), enforced in wiring and display (§ 5.2) |
| **v3.0.0** — headless contracts, silicon splits & the rename | `--once` JSON snapshot and `TelemetryCore`; DRAM bus bandwidth via `BandwidthLoadMonitor` + CPU P/E cluster & GPU pipeline splits; `--status` app query; renamed to `co-awake` — launcher, env prefix, state path | Telemetry core decoupled from GUI display concepts (§ 4.7); physical rate observation on memory controller bus histograms (§ 4.8); headless non-invasive process and hold inspection (§ 8.3); one name, one env prefix, one state path — no alias, no dual-prefix fallback (§ 8.2) |
| **v2.1.0** — menu bar trace sparkline | `--label chart` / trace display mode | 12-bar mineral sparkline directly on the status bar slot (§ 6) |
| **v2.2.0** — unified single slot display | `--display <gif\|trace\|value>` | Unified single status item geometry eliminating dual-slot jitter (§ 6) |
| **v2.3.0** — canonical CLI substrate & ergonomic menu | Runtime intent forwarding (`set`) via POSIX signal + atomic `intent.json`; enriched `--once` snapshot with `power_source`, `memory_pressure`, topology and battery diagnostics; clean 4-tier menu architecture decoupling display modes from character presets and nesting battery safety floor | CLI leads as canonical substrate, GUI projects as ergonomic view; external agents control resident GUI instance without singleton deadlock (§ 8.4); telemetry snapshot parity with menu facts (§ 4.7); eliminated dashboard radio-button misclicks and internal debug leaks (§ 6) |
| **v2.3.1** — GIF layout collapse hotfix | Disarm Keep Awake with countdown no longer collapses GIF view to zero width; decoupled GIF rasterization from status item width | Cleared legacy autoresizingMask on animationView, unifying internal layout ownership under updateDisplaySlot(); slotLength() strictly bounds frame rasterization (§ 6) |
| **v2.3.2** — Keep Awake menu checkmark exclusivity | Strict mutual exclusion between "Off" and duration rows in Section 1 of Keep Awake submenu | Duration rows only marked when sleep prevention is active, eliminating contradictory double-checked Off + Until turned off state (§ 7) |
| **v2.4.0** — one CLI grammar for agents and humans | Verb-first argv (`start` · `status` · `snapshot` · `presets` · `build`), `--preset` as a flag, idempotent `start` forwarding to a resident instance through a per-request spool, one binary-owned help with no preset list | An agent reaches the same outcome whether or not an instance is up, with one JSON reply to parse (§ 8.4); presets live only in the manifest (§ 9.1); argv that older builds emit on their own keeps working through a temporary launcher bridge (§ 2) |
| **v2.4.1** — the bridge retired | The launcher no longer reads the argv older builds emit on their own; the one-time login-item rewrite is gone with it | One spelling per command end to end: every retired form is refused with its replacement, on the terminal, with no second path to keep alive (§ 2, § 11.2) |

---

## 13. Release Hygiene & Delivery Discipline

The release version is single-sourced in the root `VERSION` file. `AppInfo.version` reads `VERSION` at
process startup, and `.agents/skills/publish-cover/scripts/build-cover-dist.sh` injects `VERSION` into
`docs/media/cover.html` (`{{VERSION}}`) when building the Cloudflare Pages bundle — so neither
`CoAwake.swift`, `README.md`, `docs/ARCHITECTURE.md`, nor `docs/media/cover.html` duplicates the version
string. A release touches only `VERSION`, the `CHANGELOG.md` release heading, and the git tag
`UpdateChecker` reads. The release procedure, the delivered-state check and the local-upgrade
verification are [`ADLC.md`](../ADLC.md) § 5; this section keeps the mechanism they rest on.

**Five surfaces, two enforcers.** `tests/qa.sh` §2 checks the four in-repo surfaces (`VERSION`,
`--help`, the `CHANGELOG.md` heading, the cover's `{{VERSION}}` template). It cannot check the tag: it
runs before the tag exists. The fifth is judged by `.githooks/pre-push` at push time, the only point the
tag can be judged; its predicate and evidence are [`ADLC.md`](../ADLC.md) § 4–5. Without it, a tag that
never left the machine tells every installed copy the old version is current, silently, with the local
repo looking fully released (v1.19.1's tag was cut and not pushed).

**The tag gates the prompt; the branch carries the code.** A behavioral change committed *after* its
release tag is an undeliverable fix (`UpdateChecker` sees equal versions and offers nothing), resolved
only by the next bump.

**Why `awake --help` cannot prove an upgrade.** It runs a transient process that reads `VERSION` from
disk. The resident process is only replaced if launchd owns it: an instance started detached (CLI
`awake`, or the in-app restart) survives `launchctl bootout`, and the `CoAwake start` that `bootstrap`
runs then sees it, replies `{"action":"unchanged"}` into `~/Library/Logs/co-awake.log` and exits —
leaving the old build in memory.

**Leaked keep-awake children are found by their `-w <pid>` signature, never by name**: the running
instance holds one legitimately, so `pkill caffeinate` or a name count would be wrong in both
directions.

**The manual menu walk is a boundary, not a gap to paper over.** Without Accessibility (TCC) a shell
cannot read an `NSMenu`, and no `LOG_*` hook carries the first row's title, submenu nesting, enabled
state or selection marks. What *is* scripted is every effect behind them: the setters, the Keep Awake
lifecycles and the `row=` strings `LOG_AWAKE` / `LOG_THERMAL` print. The structure itself is walked by
hand with `osascript tests/menu-dump.applescript <pid>`, which recurses to depth 3 and prints each row's
title, `enabled` and `AXMenuItemMarkChar`. Diff its output before and after a menu change. It proves
structure, titles and enablement. It does **not** prove the selection dot (a custom `onStateImage`, so
the mark char is empty and is printed verbatim), VoiceOver speech or keyboard reach; walk those by hand
and record them. Run it, and any hand-started instance, with an isolated `CO_AWAKE_STATE_FILE`.

| Proposal | Decision | Why Not | Protected Invariant | Re-Proposal Condition |
|---|---|---|---|---|
| A `CO_AWAKE_LOG_MENU` hook (or a first-row field on `LOG_AWAKE`) so `qa.sh` can assert menu structure | NOT ADOPTED | A new or widened hook is an interface change to the observability set. What it would close is narrow: first-row text and nesting, whose underlying effects are already asserted. | The hook set stays minimal, read-only and non-writing. | A first-row or submenu text regression ships with `qa.sh` all green, or CI without TCC must assert the first row's text. |

**`tests/qa.sh --launcher` is not in the default release run.** Its cleanup stops instances by name
(`pkill CoAwake`), which conflicts with only killing PIDs you started, and it would take down the
developer's own resident instance; who may run it is `ADLC.md` § 1. Switching its cleanup to owned
PIDs is separate work.

Don't record the cover's published state in docs — fetch it. A `curl` of the live badge settles it in one command; the flow, including the two
checks that read as a failed deploy and aren't, is the `publish-cover` skill's.
