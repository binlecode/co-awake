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
| R45 | **Install and upgrade require manual `curl \| bash` + git checkout management.** Red Line 1 keeps the app single-file unbundled Swift (no `.app`/notarization), but distribution friction can drop sharply via a Homebrew tap formula (`brew install binlecode/tap/co-awake`) packaging the tagged GitHub release tarball as-is (Master ruling 2026-12-17), compiling `CoAwake.swift` with `swiftc -O -strict-concurrency=complete` at install time into Homebrew `libexec`/`bin`. Catches: `awake` must treat a pre-built read-only Cellar binary as up to date instead of trying to compile into `libexec/build/` (in-app update row already hides outside `.git` per `docs/ARCHITECTURE.md` §9.2); `awake` launcher changes require independent review (`ADLC.md` §1). | P1 | `awake` launcher review (`ADLC.md` §1); tap repo creation |
| R33 | **The cover audit cannot see a runtime-built GIF name.** `build-cover-dist.sh` collects GIFs by a static `gifs/<name>.gif` grep, so a name assembled in script is never bundled while the audit still reports ALL PASS. The cover now writes every name literally; hand-off: make the audit fail on a `gifs/` reference it cannot resolve to a literal file. | P3 | — |
| R37 | **`build-visuals` mixes path bases.** Its "Design page" step runs `.agents/skills/publish-cover/scripts/build-cover-dist.sh` relative to the repo root while its other commands are relative to the skill directory, so that step works only from the repo root. | P3 | — |
| R31 | **Install and login-item scripts have no automated coverage.** `install.sh`, `uninstall.sh` and `scripts/*-login-item.sh` are checked only by the release's own `install.sh --login` on the Master's Mac; `tests/qa.sh` has no launchd isolation. | P3 | When an install regression ships |
