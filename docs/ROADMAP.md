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

Active plan: [PLAN-simplify.md](PLAN-simplify.md), the approved v4.0.0 simplification (S0–S8), worked on branch `simplify`; this line goes when the plan is absorbed and deleted.

Ordered by ROI, highest first — value against cost, not just the priority band. Each row is one line of
tracking: what is wrong, and where the design lives. Mechanism, schema, parameters and verification live
in the design the row points to — never restated here.

| ID | Item | Pri | Blocked by |
|---|---|---|---|
| R32 | **A booting instance can forward to a younger transient process of the same binary and exit, leaving no instance.** Cause: `IntentForwarder.residentInstance()` (`CoAwake.swift`) returns `ProcessProbe.oldestMatch` of its own name, excluding itself; the oldest-is-resident premise (comment on `oldestMatch`) fails for the instance that is itself still booting, which sees only younger transient processes (the launcher's `CO_AWAKE_FORWARD_ONLY` child, `status`, `snapshot`, another `start`) and forwards its own launch to one of them. Seen twice on Master-run `tests/qa.sh --launcher` (2026-12-08 at `3720d56`, 2026-12-09 at `9b1e201`): the §6 victim's detached log `~/Library/Logs/co-awake.log` records `{"action":"forwarded","pid":<forwarder>}`, the forwarder then fails `instance N exited before it could be told`, §6 "second start forwards" FAILs, and `./awake --foreground` finds no instance and runs a foreground app with no exit window, so the gate hangs until Ctrl-C. Real-world exposure: login-item start racing an agent's `awake snapshot`/`status` can leave the menu bar empty. Fix candidate: accept only a match whose `ProcessProbe.startTime(of:)` is earlier than the caller's own start, so a booting instance never adopts a younger process while a transient caller still finds the resident one. Hand-off: (1) red first — a `tests/qa.sh` case that boots a check-build instance and runs `status` or a forward during its boot, red on current code; (2) give §6's bare `./awake --foreground` a bounded `CO_AWAKE_EXIT_AFTER` so a broken refusal reports FAIL instead of hanging; (3) new test cases are ordinary reviewed changes (`ADLC.md` §1); (4) acceptance is a `--launcher` run with no resident instance: §6 NOTEs and runs nothing beside one, so the Master stops the login item, runs it, and restores with `launchctl kickstart gui/$(id -u)/com.binle.coawake`. Design: `docs/ARCHITECTURE.md` §2, §8.4. | P1 | — |
| R33 | **The cover bundle misses the runtime-built GIF.** `docs/media/cover.html` builds `'../gifs/running-horse-'+(dark?'white':'black')+'.gif'` in script for the light appearance, while `build-cover-dist.sh` collects GIFs with a static `gifs/<name>.gif` grep, so `running-horse-black.gif` is never bundled and the self-contained audit still reports ALL PASS. The live v3.3.2 deploy (2026-12-09) ships without it, so the light-appearance mock is likely broken (not visually checked). Hand-off: either reference both tones as literal names in the cover or have the build copy both tones of every preset it finds; make the audit fail on a runtime-built name it cannot resolve; then rebuild and redeploy via `publish-cover` after the Master confirms that deploy. | P2 | — |
| R37 | **`build-visuals` mixes path bases.** Its "Design page" step runs `.agents/skills/publish-cover/scripts/build-cover-dist.sh` relative to the repo root while its other commands are relative to the skill directory, so that step works only from the repo root. | P3 | — |
| R40 | **An unreadable process table reads as "nobody resident".** `ProcessProbe.bestMatch` returns nil when its `KERN_PROC_UID` `sysctl` fails, so `IntentForwarder.residentInstance()` launches, which could stack a second instance; the sibling failure (own start time unreadable) is already fatal. Hand-off: make the list-read failure fatal on the `start` path too, keeping `status`'s read-only answer honest (absent rather than `running:false`). | P3 | — |
| R31 | **Login-item scripts have no automated coverage.** `scripts/install-login-item.sh`, `scripts/uninstall-login-item.sh` and the login-item step of `uninstall.sh` (launchctl failure vs. no job, restore on failed bootstrap, job registered without a plist) are verified only by hand-run sandbox probes; `tests/qa.sh` never drives them because it has no launchd isolation. `install.sh`'s own login-item step is covered by `tests/install-smoke.sh` only for the restart line printed without `--login` (a registered stand-in job vs. none); its `--login` branch calls `install-login-item.sh` and is not driven by any test. | P3 | Worth a `qa.sh` case only if these scripts change again |
