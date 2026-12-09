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
| R31 | **Login-item scripts have no automated coverage.** `scripts/install-login-item.sh`, `scripts/uninstall-login-item.sh` and the login-item step of `uninstall.sh` (launchctl failure vs. no job, restore on failed bootstrap, job registered without a plist) are verified only by hand-run sandbox probes; `tests/qa.sh` never drives them because it has no launchd isolation. | P3 | Worth a `qa.sh` case only if these scripts change again |
| R32 | **`tests/qa.sh --launcher` §6 hangs at the `--foreground` singleton check.** On the 2026-12-09 run (`3720d56`), `./awake --foreground` beside the victim instance started a foreground `CoAwake` with no exit window instead of exiting 1, so the gate never printed its summary; §1–§5 and the first three §6 cases passed. Undiagnosed: the victim may have exited before the check, or the guard races (`docs/ARCHITECTURE.md` §2). | P2 | A Master-run `--launcher` repro (ADLC §1) |
| R33 | **The cover bundle misses the runtime-built GIF.** `docs/media/cover.html` builds `running-horse-black.gif` in script for a light appearance, while `build-cover-dist.sh` collects GIFs by a static grep, so the deployed bundle lacks it and the audit still reports ALL PASS. | P2 | — |
| R34 | **`docs/ARCHITECTURE.md` §2 no-arguments invariant names the wrong retired variables:** `CO_AWAKE_PATH`, `CO_AWAKE_LABEL` instead of `CO_AWARENESS_PATH`, `CO_AWARENESS_LABEL`. | P3 | — |
| R35 | **`tests/qa.sh` §2 launcher-build refusal row is mislabelled:** it asserts `CO_AWARENESS_X` but its PASS/FAIL label says `CO_AWAKE_X`. | P3 | — |
