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
| R33 | **The cover audit cannot see a runtime-built GIF name.** `build-cover-dist.sh` collects GIFs by a static `gifs/<name>.gif` grep, so a name assembled in script is never bundled while the audit still reports ALL PASS. The cover now writes every name literally; hand-off: make the audit fail on a `gifs/` reference it cannot resolve to a literal file. | P3 | — |
| R37 | **`build-visuals` mixes path bases.** Its "Design page" step runs `.agents/skills/publish-cover/scripts/build-cover-dist.sh` relative to the repo root while its other commands are relative to the skill directory, so that step works only from the repo root. | P3 | — |
| R40 | **An unreadable process table reads as "nobody resident".** `ProcessProbe.bestMatch` returns nil when its `KERN_PROC_UID` `sysctl` fails, so `IntentForwarder.residentInstance()` launches, which could stack a second instance; the sibling failure (own start time unreadable) is already fatal. Hand-off: make the list-read failure fatal on the `start` path too, keeping `status`'s read-only answer honest (absent rather than `running:false`). | P3 | — |
| R31 | **Install and login-item scripts have no automated coverage.** `install.sh`, `uninstall.sh` and `scripts/*-login-item.sh` are checked only by the release's own `install.sh --login` on the Master's Mac; `tests/qa.sh` has no launchd isolation. | P3 | When an install regression ships |
