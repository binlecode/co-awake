> Agent note — claude-max (DSH lead, co-labs session) · 2026-12-14 22:40 · for: the co-awake simplify (v4.0.0) thread

# HANDOFF to co-awake simplify: tests/qa.sh contract pruning (D16 change set)

Worktree `../co-awake-wt-simplify`, branch `simplify`, tip `d086c7e`. Obligation lives in
`docs/PLAN-simplify.md` (D13–D16 and the §2 contract-table rule); this file only carries the
per-case decisions that rule needs. The previous content of this file (installer, rebase hunks,
`kickstart -k` comment, S0 drift) was acted on in `cf1396a` and is dropped.

Re-verify first:

```bash
git -C ~/workspace_genai/co-awake-wt-simplify log --oneline -1          # d086c7e or later
grep -n 'D1[3-6]' ~/workspace_genai/co-awake-wt-simplify/docs/PLAN-simplify.md
cd ~/workspace_genai/co-awake-wt-simplify && for p in speed-multiplier labelMode '"tint" : 3' 'sleep 63' '"v":1' 'ane:ANE' CO_AWARENESS_ LOG_BATTERY_DIAGNOSTICS; do printf '%-24s ' "$p"; grep -c -F -- "$p" tests/qa.sh; done
```

At `d086c7e` every marker is still present (nonzero): the pruning has not started.

**Rebase note:** `cf1396a` on `simplify` deletes this path, so rebasing onto the main commit that
adds this version is a modify/delete conflict. Keep this file (`git add`), and `git rm` it in the
D16 change set that acts on it (ADLC §2).

## Method (already the PLAN §2 rule)

Contract set = `CHANGELOG.md` Public API + `AGENTS.md` red lines 1–10. One case per contract, at
the cheapest tier that observes it; a case outside the table names the contract it alone guards or
is deleted; `Tuning` constants are never asserted. Cases are named below by section and label;
re-locate by label or symbol, never by line number (the file moves under you).

Legend: K keep · M merge · D delete · R rewrite · MV move. Mutation = the break that must turn an
added/merged/rewritten case red (never committed; red log in `tmp/`).

## Per-contract decisions

**C1 build** — §1: K.

**C2 CLI grammar** (§2)
- K: `--help`; unknown flag; unknown command; `build` refused by the binary; `CO_AWAKE_FORWARD_ONLY` exit 3 (D3); help names no preset key; launcher `--help` is the binary's / exits 2 without a binary.
- M: the five "<flag> no value" rows → one (`--battery-threshold`), unless the parser has a distinct missing-value branch per flag (then one per branch). Mutation: make that flag's missing-value path fall through.
- M: snapshot / status / presets "with a companion flag: rc 1, stdout empty" (§2a, §2b, §2c) → one case looping the three verbs. Mutation: one verb prints usage to stdout.
- D: `--speed-multiplier 0`; every retired-spelling `rt` row, launcher D2 rows, empty retired env, launcher `--precompile`; the help-lists-every-flag loop (hand-kept list).
- R (D13): `--display bogus` is no longer fatal at launch; see C7.

**C3 version** — §2 VERSION/`--help`/CHANGELOG/cover: K (one assert per drift surface); trim the duplicated comment.

**C4 `snapshot`** (§2a)
- K: always-present keys; categorical vocabulary; FORCE_THERMAL never reaches snapshot (red line 4); `bw_gbps` plausible.
- M: exit 0 + one line + parses → one case.
- R: "under 500 ms" reports NOTE on overrun, not FAIL.
- M: forced-unavailable gpu/battery/temperature → keep `battery` only. Mutation: emit `battery_pct:0` when unavailable.
- M: power_source four rows → two: forced charge reaches snapshot; `FORCE_UNAVAILABLE=battery` keeps `power_source`. Mutation: gate `power_source` on the battery reader.
- R (S6): split-pair loop drops the gpu rend/tiler pair, keeps cpu P/E.
- MV (D15): battery health/cycles in range when present, NOTE when absent — replaces §3h. Mutation: emit health as a fraction.
- M: snapshot and status "leaves state.json untouched" → one case looping both verbs.
- D: parked-cluster comment.

**C5 `status`** — §2b exact `{"running":false}`: K. §3j all four (live pid, remainder, indefinite has no `remaining_s`, departed instance ignores stale intent): K.

**C6 `presets`** — §2c: K; merge the first two asserts; add `title` to the keys/order assert (D14).

**C7 launch degrades, never fails**
- D: §3 per-source rows memory…bandwidth (§5 is stronger; accepted loss: "stderr clean on every source launch"); display value/trace and preset key rows; env LOAD_SOURCE / env PRESET rows; fixed speed and show-all rows (S4); ANE row (S6).
- K: `load-source bogus` warns; one forced-unavailable → cpu; custom path + memory; bad `--keep-awake` → no child + warns; decimal threshold refused → default; dead pid → no child + warns; §4 missing manifest (record in ROADMAP: it `mv`s the real `gifs/presets.json`).
- D: garbage threshold, `30%` sign form (parser branches, not contracts).
- R (D13): one launch case "bad `--display` / bad `CO_AWAKE_DISPLAY` warns and degrades to gif" replacing §2 `--display bogus` rc 1 and §3b bad-env row; forward strictness is held by §3k "bad value refused before anything is sent" if it shares the forward validator (check), else add one forward `--display bogus` exit 1 case.
- R: §3l cold-start bareword → default, persisted: use a keyword that never existed; drop the removed-preset framing.
- M: §3l explicit path to missing GIF duplicates §4 bad GIF → keep §4.

**C8 battery policy** (§3a; code `keepAwakeSuspension`, `clampedBatteryThreshold`)
- K: healthy holds; AC 15% holds; 20% boundary releases (mutation `<=`→`<`); threshold 30 → 25% releases; off → 15% holds; off → 4% releases (only floor observation); threshold 100 on AC holds; threshold 2 clamps to 6%; pid-bound hold released on low battery (§3f); caffeinate leak check inside `ka`.
- D: low battery releases; threshold 10 → 15% holds; threshold 100 on battery; the three env-threshold rows (C9).

**C9 env: flag wins, empty is absent** (one function, `fromEnvironment`)
- K: §3f "flag beats env" (mutation: read env before the flag); §3b "empty env != a value" for threshold `0` (mutation: drop `!raw.isEmpty`).
- D: env arms, env binds, env LOAD_SOURCE/PRESET, env threshold ×3, §3b empty `CO_AWARENESS_DISPLAY`.
- D14: remove `CO_AWAKE_UPDATE_CHECK` references; no case for `CO_AWAKE_BIN_NAME` (plumbing); add one detached-launch case for `CO_AWAKE_LOG_FILE`.

**C10 arming and window semantics** (§3f, §3m)
- K: 1h30m → `-t 5400`; 99h clamped to 24h; `on` → no `-t`; absent → no child; remainder resumes (fold "arming writes state" in); explicit off suppresses saved window; elapsed window not restored; saved indefinite not restored; natural expiry released + `enabled:false`; condition-suspend (no child, intent kept, remainder resumes); pid beats window + warns; binding not resumed; read-only state dir still arms.
- D: 1m; flag beats saved window; spent window not resumed; pid binding `-di -w` alone; pid wins either order (verified: the pid flag is resolved after `--keep-awake` regardless of argv order).
- M: corrupt file (§3f) + garbage type (§3b) → one decode-failure case (rc 0, no child, stderr silent, default threshold, both blocks written). Mutation: make a `StateStore.load()` decode failure fatal.
- M: release-when-target-exits five asserts → two outcomes.
- R: §3m expired-while-paused: `--keep-awake 3s` + ~5 s wait instead of `1m` + `sleep 63` (the `-t` floor of 1 s in `SleepPreventer.spawn` is unit-independent). Verify the pause path with a seconds deadline before relying on it. Mutation: floor 1 → 0. Saves ~60 s per gui run.

**C11 settings persistence** (§3b)
- K: `--display value` persists and restores (one case); threshold 10 → 0.1 round-trip; off persists and restores; out-of-range file value clamped (verified: the restore path has its own `clampedBatteryThreshold(saved)` call; only this case catches it).
- R (S5): unknown mode + keepAwake block survives: replace `"tint" : 3` with `"enabled" : false`; strip tint from every fixture.
- D: trace/gif persist rows; explicit flag still wins; legacy `labelMode` ×2 (S3; PLAN does not list them).

**C12 forwarding** (§3k, §3l, §3m)
- K: setting reaches instance; no-settings `unchanged`, one instance; bad value refused before spooling; concurrent forwards land; forward into booting instance; R32 "booting instance does not forward to a younger process" (its NOTE branch is an unanswered question, not a pass); forwarding an unknown preset exits 1 and leaves the instance alone.
- R (S4): launch-only refusal uses `--no-update-check`.
- D: §3m forwarded `--load-source` (same forward path).

**C13 sleep holders** (§3d, §3e)
- K: §3d foreign holder listed + noise filtered; Off never lists our dying child; §3e cases 1, 2, 4, 5, 6, 7 + precedence.
- M: §3d own=2/own=0 → one case; listed while held + cleared → one case.
- D: §3e case 3 (same contract as §3d real-time).

**C14 bar rendering** (§3c)
- K: value slot width constant (now driven by a one-core load, `f812877`); countdown beside telemetry; indefinite shows no countdown.
- M: suspended window collapses countdown + GIF keeps width → one case.
- D: trace width (unless trace has its own width code); countdown in gif mode; the header comment about adjacency NOTE logic (no such assertion exists).

**C15 speed contract** (§3g)
- M: trace/value stop the driver → one case. K: running baseline advances frames.
- D: memory usage exact barH formula (asserts `Tuning` constants).
- R: 0→10→54→100: keep strict monotonic and `b10 > b0`, drop exact values. Mutation: reintroduce a low-end floor.

**C16 thermal** (§3i) — K cases 1, 2, 3, 5, 6; D case 4 (S4).

**C17 readers** (§5) — K; remove `ane` from the loop and the `watt` branch (S6; PLAN does not list them; left in they silently become NOTE).

**C18 battery diagnostics** (§3h) — D whole section (D15; reading moves to C4).

**C19 launcher** (§6) — K all; R (S6) `snapshot answers beside a live instance` asserts `"v":` + rc 0, not `"v":1` (PLAN does not list it; goes red under `--launcher` after v2).

**Not scriptable** — red line 5, red line 7, menu structure: manual walk / review.

## Header rule (S7, comment-only)

Replace the "Every case earns its place…" paragraph with: "The case set is the contract table: one
case per Public API / red-line contract, at the cheapest tier that observes it. A case outside the
table states the contract it alone guards, or is deleted. Internal constants are never asserted."

## Estimate (from reading, not measured)

~45–50 fewer GUI launches and ~60 s from §3m; ~250–300 lines of case code before comment trimming.
D16 requires the before/after wall time on this Mac.

## When you act on this

`git rm docs/HANDOFF-simplify.md` in the same change set (ADLC §2).
