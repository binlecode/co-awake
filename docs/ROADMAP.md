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
| R30 | **`--core` is red on a fresh checkout.** With no repo binary `./CoAwake`, the launcher's retired-`CO_AWARENESS_*` refusal names only `CO_AWAKE_*`, not the replacement, so `tests/qa.sh` §2 "launcher refuses CO_AWAKE_DISPLAY" fails (CI core, new worktrees); green once `./awake build` has run. Fix the launcher message or the case. | P1 | — |
| R31 | **Login-item scripts have no automated coverage.** `scripts/install-login-item.sh`, `scripts/uninstall-login-item.sh` and the login-item step of `uninstall.sh` (launchctl failure vs. no job, restore on failed bootstrap, job registered without a plist) are verified only by hand-run sandbox probes; `tests/qa.sh` never drives them because it has no launchd isolation. | P3 | Worth a `qa.sh` case only if these scripts change again |
