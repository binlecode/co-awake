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
| R33 | **The cover bundle misses the runtime-built GIF.** `docs/media/cover.html` builds `'../gifs/running-horse-'+(dark?'white':'black')+'.gif'` in script for the light appearance, while `build-cover-dist.sh` collects GIFs with a static `gifs/<name>.gif` grep, so `running-horse-black.gif` is never bundled and the self-contained audit still reports ALL PASS. The live v3.3.2 deploy (2026-12-09) ships without it, so the light-appearance mock is likely broken (not visually checked). Hand-off: either reference both tones as literal names in the cover or have the build copy both tones of every preset it finds; make the audit fail on a runtime-built name it cannot resolve; then rebuild and redeploy via `publish-cover` after the Master confirms that deploy. | P2 | — |
| R37 | **`build-visuals` mixes path bases.** Its "Design page" step runs `.agents/skills/publish-cover/scripts/build-cover-dist.sh` relative to the repo root while its other commands are relative to the skill directory, so that step works only from the repo root. | P3 | — |
| R40 | **An unreadable process table reads as "nobody resident".** `ProcessProbe.bestMatch` returns nil when its `KERN_PROC_UID` `sysctl` fails, so `IntentForwarder.residentInstance()` launches, which could stack a second instance; the sibling failure (own start time unreadable) is already fatal. Hand-off: make the list-read failure fatal on the `start` path too, keeping `status`'s read-only answer honest (absent rather than `running:false`). | P3 | — |
| R31 | **Login-item scripts have no automated coverage.** `scripts/install-login-item.sh`, `scripts/uninstall-login-item.sh` and the login-item step of `uninstall.sh` (launchctl failure vs. no job, restore on failed bootstrap, job registered without a plist) are verified only by hand-run sandbox probes; `tests/qa.sh` never drives them because it has no launchd isolation. `install.sh`'s own login-item step is covered by `tests/install-smoke.sh` only for the restart line printed without `--login` (a registered stand-in job vs. none); its `--login` branch calls `install-login-item.sh` and is not driven by any test. | P3 | Worth a `qa.sh` case only if these scripts change again |
