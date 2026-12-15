#!/bin/bash
# QA harness for co-awake — the release gate.
# Run from the repo root:  tests/qa.sh
#
# Coverage tiers (the boundary CI is built around — see README "Testing & CI"):
#   core      §1 build (warning-clean) · §2 CLI parse + version · §2a `snapshot` · §2b `status` ·
#             §2c `presets` · §2d pre-push hook fixtures (tests/test-pre-push-hook.sh). Never boots
#             the GUI, so it runs on any macOS (incl. a headless CI runner). This is the
#             required gate — and it is deliberately THIN: §1–§2c drive the real compiled binary
#             (which needs a status item for anything more), §2d drives the real hook through real
#             `git push` into throwaway bare repos.
#
#   gui       §3 launch lifecycle · §3a Keep Awake battery conditions · §3b settings persistence ·
#             §3c label slot geometry · §3d other sleep assertions · §3e machine sleep-hold state ·
#             §3f Keep Awake launch arming · §3g animation driver & display modes ·
#             §3i kernel thermal pressure · §3j `status` live · §3k idempotent `start` ·
#             §3l unknown preset keyword · §3m expired-while-paused window ·
#             §5 reader readouts · §4 error paths. These boot NSApplication + create an NSStatusItem, so
#             they need an active WindowServer (GUI) session. Fine on a logged-in Mac; best-effort on
#             hosted runners.
#   launcher  §6 launcher wrapper: singleton guard, `build`, and the build's safety against a
#             live instance. Opt-in only. Stops only the processes it started; with any CoAwake
#             instance already resident (login item, a hand-started ./awake) it prints NOTE and
#             runs nothing, since the guard would answer every start with that instance.
#   manual    what no hook can reach: the menu clicks (no agent can drive an NSMenu here) and how the
#             rows LOOK. Never scripted, and never faked either — a case that cannot be observed
#             prints NOTE, which is an unanswered question, not a pass.
#
# The case set is the contract table: one case per Public API / red-line contract, at the cheapest tier
# that observes it. A case outside the table states the contract it alone guards, or is deleted.
# Internal constants are never asserted. A timing-starved observation is a NOTE, not a FAIL.
#
# Usage:
#   tests/qa.sh                 core + gui              (local default — unchanged behavior)
#   tests/qa.sh --core          core only              (headless / CI-safe subset)
#   tests/qa.sh --gui           build + gui only        (best-effort GUI job)
#   tests/qa.sh --all           core + gui + launcher   (§6 NOTEs when singleton=true)
#   tests/qa.sh --help
#
# Exits 0 only if every section that ran passes.
set -uo pipefail
cd "$(dirname "$0")/.."

RUN_NONGUI=1   # §2
RUN_GUI=1      # §3, §4, §5
RUN_LAUNCHER=0 # §6
for arg in "$@"; do
  case "$arg" in
    --core|--no-gui) RUN_GUI=0 ;;
    --gui)           RUN_NONGUI=0 ;;
    --all)           RUN_LAUNCHER=1 ;;
    -h|--help)
      awk 'NR==1{next} /^#/{sub(/^# ?/,"");print;next} {exit}' "$0"; exit 0 ;;
    *) echo "unknown flag: $arg (try --help)"; exit 2 ;;
  esac
done

mkdir -p tmp                 # tmp/ is gitignored; a fresh checkout (CI) won't have it
mkdir -p tmp/qa-default-state
rm -rf tmp/qa-default-state/*
# The run-wide sandbox: every launch writes here unless a case points somewhere narrower.
QA_DEFAULT_STATE="$PWD/tmp/qa-default-state/state.json"
QA_DEFAULT_LOG="$PWD/tmp/qa-default-state/co-awake.log"
export CO_AWAKE_STATE_FILE="$QA_DEFAULT_STATE"
export CO_AWAKE_LOG_FILE="$QA_DEFAULT_LOG"
# Per-run name: every probe's needle is the binary's own name, so concurrent runs cannot see each other.
BIN=./tmp/awake-check-$$-q
trap 'rm -f "$BIN"' EXIT   # an interrupted run leaves no per-run binary
GIF="$PWD/gifs/totoro.gif"
total_fail=0

host_app_support="$HOME/Library/Application Support"
record_host_state() {
  for d in co-awake; do
    if [ -d "$host_app_support/$d" ]; then
      echo -n "$d:dir "
      [ -f "$host_app_support/$d/state.json" ] && stat -f "%m %z" "$host_app_support/$d/state.json" || echo "no-state"
      [ -d "$host_app_support/$d/intents" ] && (ls -1 "$host_app_support/$d/intents" 2>/dev/null | tr "\n" "," || true) || echo "no-intents"
    else
      echo "$d:absent"
    fi
  done
  # The detached-launch log is the other real file a sandbox escape writes (awake's default path).
  host_log="$HOME/Library/Logs/co-awake.log"
  [ -f "$host_log" ] && echo "log:$(stat -f '%m %z' "$host_log")" || echo "log:absent"
}
host_state_before=$(record_host_state)
section(){ printf '\n=== %s ===\n' "$1"; }
skip(){ printf '\n=== %s ===\n  SKIPPED (%s)\n' "$1" "$2"; }

# --- §1 Build (warning-clean) — always: the gate AND the prerequisite for §2/§3/§4 ---------
section "§1 build (warning-clean) [core]"
# Both halves: swiftc can exit non-zero with nothing on stderr.
out=$(swiftc -O -strict-concurrency=complete CoAwake.swift -o "$BIN" 2>&1); rc=$?
if [ "$rc" = 0 ] && [ -z "$out" ]; then echo "  PASS build exit 0, warning-clean"
else echo "  FAIL build rc=$rc, output:"; echo "$out"; total_fail=$((total_fail+1)); fi

# --- §2 CLI parse + version [core] -----------------------------------------
if [ "$RUN_NONGUI" = 1 ]; then
section "§2 CLI parse paths [core]"
pass=0; fail=0
chk(){ [ "$2" = "$3" ] && { echo "  PASS [$1] rc=$3"; pass=$((pass+1)); } || { echo "  FAIL [$1] want $2 got $3"; fail=$((fail+1)); }; }
# Only the FATAL parse contracts live here; every flag is launched for real, with a real assertion, in §3–§5.
$BIN --help >/dev/null 2>&1;                        chk "--help" 0 $?
$BIN --width 2 >/dev/null 2>&1;                     chk "unknown flag rejected" 1 $?
$BIN foo bar >/dev/null 2>&1;                       chk "unknown command rejected" 1 $?
# A value flag with no value exits 1 before launching; bounded, so a broken parser fails instead of hanging.
CO_AWAKE_EXIT_AFTER=2 $BIN --battery-threshold >/dev/null 2>&1; chk "a value flag with no value" 1 $?
$BIN build >/dev/null 2>&1;                         chk "build refused by the binary (launcher's)" 1 $?
# The launcher's forward-only run with nobody resident answers with the private status 3 and boots nothing.
CO_AWAKE_FORWARD_ONLY=1 $BIN --display value >/dev/null 2>&1; chk "forward-only with nobody resident" 3 $?
# Presets are data: `presets` lists them, and the help names none.
leak=$(for k in $(plutil -extract presets json -o - gifs/presets.json | grep -Eo '"key":"[^"]+"' | cut -d'"' -f4); do
  $BIN --help 2>&1 | grep -qw -- "$k" && printf ' %s' "$k"; done)
[ -z "$leak" ] && { echo "  PASS --help names no preset key"; pass=$((pass+1)); } || { echo "  FAIL --help names preset keys:$leak"; fail=$((fail+1)); }
# The launcher keeps no help of its own.
out=$(./awake --help 2>&1); rc=$?
if [ -x ./CoAwake ]; then
  { [ "$rc" = 0 ] && grep -q "^Usage:" <<< "$out"; } && { echo "  PASS launcher --help is the binary's"; pass=$((pass+1)); } || { echo "  FAIL launcher --help (rc=$rc)"; fail=$((fail+1)); }
else
  { [ "$rc" = 2 ] && grep -q "build" <<< "$out"; } && { echo "  PASS launcher --help with no binary exits 2 naming build"; pass=$((pass+1)); } || { echo "  FAIL launcher --help with no binary (rc=$rc: $out)"; fail=$((fail+1)); }
fi
# Version is single-sourced in VERSION.
VER=$(tr -d '[:space:]' < VERSION 2>/dev/null || true)
[[ "$VER" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && { echo "  PASS VERSION is valid semver ($VER)"; pass=$((pass+1)); } || { echo "  FAIL VERSION invalid ($VER)"; fail=$((fail+1)); }
vchk(){ grep -q "$2" "$3" && { echo "  PASS $1"; pass=$((pass+1)); } || { echo "  FAIL $1 ($3)"; fail=$((fail+1)); }; }
$BIN --help 2>&1 | grep -q "co-awake $VER" && { echo "  PASS --help shows $VER"; pass=$((pass+1)); } || { echo "  FAIL --help missing $VER"; fail=$((fail+1)); }
vchk "CHANGELOG shows $VER"            "## \[$VER\]"        CHANGELOG.md
vchk "cover uses {{VERSION}} template" ">v{{VERSION}}<"     docs/media/cover.html
echo "  parse: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))
else
skip "§2 CLI parse paths [core]" "core tier not selected (--gui)"
fi

# The snapshot path builds no GUI, so a pass in this tier is the headless proof.
if [ "$RUN_NONGUI" = 1 ]; then
section "§2a snapshot [core — headless proof]"
pass=0; fail=0
ok(){ [ "$2" = 1 ] && { echo "  PASS $1"; pass=$((pass+1)); } || { echo "  FAIL $1 ($3)"; fail=$((fail+1)); }; }
J=tmp/qa-once.json; E=tmp/qa-once.err

# One reading, timed. /usr/bin/time -p rather than $SECONDS: the whole budget is sub-second.
real=$( { /usr/bin/time -p $BIN snapshot >"$J"; echo $? >tmp/qa-once.rc; } 2>&1 | awk '/^real/{print $2}' )
rc=$(cat tmp/qa-once.rc); rm -f tmp/qa-once.rc
plutil -convert json -o - - <"$J" >/dev/null 2>&1; pj=$?
ok "exit 0, exactly one line, parses as JSON" \
   "$([ "$rc" = 0 ] && [ "$(wc -l <"$J" | tr -d ' ')" = 1 ] && [ "$pj" = 0 ] && echo 1 || echo 0)" "rc=$rc got: $(cat "$J")"
# The keys every supported macOS answers.
miss=""; for k in '"v":2,' '"cpu_pct":' '"mem_pct":'; do grep -q -- "$k" "$J" || miss="$miss $k"; done
ok "carries the always-present keys" "$([ -z "$miss" ] && echo 1 || echo 0)" "missing:$miss"
# The categorical keys a caller gates work on.
for kv in "memory_pressure:normal|warn|critical" "power_source:ac|battery" "thermal:nominal|fair|serious|critical"; do
  k=${kv%%:*}; allowed=${kv#*:}
  if grep -q "\"$k\":" "$J"; then
    v=$(sed -E "s/.*\"$k\":\"([^\"]*)\".*/\1/" "$J")
    ok "$k is a stated level ($v)" "$(echo "$v" | grep -qxE "$allowed" && echo 1 || echo 0)" "got $v"
  else
    echo "  NOTE [$k absent — the system did not state it on this run]"
  fi
done
awk -v r="$real" 'BEGIN{exit !(r>0 && r<0.5)}' \
  || echo "  NOTE [snapshot took ${real}s wall, over the 0.5 s budget: timing, not a contract]"

# An unavailable source is an ABSENT key, never a null or a 0. battery carries the most keys.
CO_AWAKE_FORCE_UNAVAILABLE=battery $BIN snapshot >"$J" 2>/dev/null; rc=$?
leaked=""; for k in battery_pct battery_a battery_health_pct battery_cycles; do grep -q "\"$k\":" "$J" && leaked="$leaked $k"; done
ok "forced-unavailable battery drops its keys" "$([ "$rc" = 0 ] && grep -q '"v":' "$J" && [ -z "$leaked" ] && echo 1 || echo 0)" "rc=$rc leaked:$leaked got: $(cat "$J")"

# power_source comes from the IOPS supply description, not the charge reader.
CO_AWAKE_FORCE_BATTERY=15:battery $BIN snapshot >"$J" 2>/dev/null
ok "a forced charge reaches the snapshot" \
   "$(grep -q '"battery_pct":15.0' "$J" && grep -q '"power_source":"battery"' "$J" && echo 1 || echo 0)" "got: $(cat "$J")"
CO_AWAKE_FORCE_UNAVAILABLE=battery CO_AWAKE_FORCE_BATTERY=15:ac $BIN snapshot >"$J" 2>/dev/null
ok "power_source survives a disabled charge reader" \
   "$(! grep -q '"battery_pct"' "$J" && grep -q '"power_source":"ac"' "$J" && echo 1 || echo 0)" "got: $(cat "$J")"

# FORCE_THERMAL drives the menu's annotation.
lvl(){ sed -nE 's/.*"thermal":"([a-z]+)".*/\1/p' "$J"; }
$BIN snapshot >"$J" 2>/dev/null; rc0=$?; t0=$(lvl)
if [ "$rc0" != 0 ]; then
  ok "initial thermal snapshot exits 0" 0 "rc0=$rc0"
elif [ -z "$t0" ]; then
  echo "  NOTE [thermal absent on this run — FORCE_THERMAL isolation not observable]"
else
  fl=critical; [ "$t0" = critical ] && fl=fair
  CO_AWAKE_FORCE_THERMAL=$fl $BIN snapshot >"$J" 2>/dev/null; rcf=$?; tf=$(lvl)
  $BIN snapshot >"$J" 2>/dev/null; rc1=$?; t1=$(lvl)
  if [ "$rcf" != 0 ] || [ "$rc1" != 0 ]; then
    ok "FORCE_THERMAL=$fl snapshot runs exit 0" 0 "rcf=$rcf rc1=$rc1"
  elif [ "$t0" != "$t1" ]; then
    echo "  NOTE [real thermal moved $t0 -> $t1 during the check — FORCE_THERMAL isolation not judged]"
  else
    ok "FORCE_THERMAL=$fl does not reach the snapshot (real $t0, forced run $tf)" \
       "$([ "$tf" = "$t0" ] && echo 1 || echo 0)" "real=$t0 forced-run=${tf:-absent}"
  fi
fi

# Hardware-conditional readings: presence is a NOTE; what is unconditional is that a split arrives whole.
$BIN snapshot >"$J" 2>/dev/null
ha=$(grep -c '"cpu_p_pct":' "$J"); hb=$(grep -c '"cpu_e_pct":' "$J")
ok "cpu_p_pct and cpu_e_pct are both present or both absent" "$([ "$ha" = "$hb" ] && echo 1 || echo 0)" "p=$ha e=$hb"
[ "$ha" = 1 ] || echo "  NOTE [no published cluster map: P/E split unavailable]"
# The bus reading: plausible, never a silent 0.0.
if grep -q '"bw_gbps":' "$J"; then
  bw=$(sed -E 's/.*"bw_gbps":([0-9.]+).*/\1/' "$J")
  ok "bw_gbps is a plausible rate (${bw} GB/s)" "$(awk -v v="$bw" 'BEGIN{print (v>0 && v<10000) ? 1 : 0}')" "got $bw"
else
  echo "  NOTE [no AMCC bus histogram on this machine: bw_gbps absent]"
fi
# Battery health is a percent and cycles a count, both together (desktops: NOTE).
if grep -q '"battery_health_pct":' "$J" && grep -q '"battery_cycles":' "$J"; then
  h=$(sed -E 's/.*"battery_health_pct":([0-9.]+).*/\1/' "$J"); c=$(sed -E 's/.*"battery_cycles":([0-9]+).*/\1/' "$J")
  ok "battery health and cycles in range (${h}%, ${c})" "$(awk -v h="$h" -v c="$c" 'BEGIN{print (h>1 && h<=150 && c>=0 && c<100000) ? 1 : 0}')" "h=$h c=$c"
else
  echo "  NOTE [no battery diagnostics on this machine: health/cycles absent]"
fi

rm -f "$J" "$E"
echo "  snapshot: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))
else
skip "§2a snapshot [core]" "core tier not selected (--gui)"
fi

# Core tier for the same reason as §2a: the path builds no NSApplication.
if [ "$RUN_NONGUI" = 1 ]; then
section "§2b status [core]"
pass=0; fail=0
ok(){ [ "$2" = 1 ] && { echo "  PASS $1"; pass=$((pass+1)); } || { echo "  FAIL $1 ($3)"; fail=$((fail+1)); }; }
J=tmp/qa-status.json; E=tmp/qa-status.err

# Nothing resident is an ANSWER, not a failure.
$BIN status >"$J" 2>"$E"; rc=$?
ok "exit 0 with nothing resident" "$([ "$rc" = 0 ] && echo 1 || echo 0)" "rc=$rc"
ok "…and stdout is exactly {\"running\":false}" \
   "$([ "$(cat "$J")" = '{"running":false}' ] && echo 1 || echo 0)" "got: $(cat "$J")"

# Read-only queries never write the state file (status reads it, snapshot must not open it).
ST=tmp/qa-status-state.json; written=""
for v in snapshot status; do
  printf '{"version":1,"keepAwake":{"enabled":true}}' >"$ST"; touch -t 202001010000 "$ST"
  before=$(stat -f '%m %z' "$ST"); CO_AWAKE_STATE_FILE="$ST" $BIN $v >/dev/null 2>&1
  [ "$(stat -f '%m %z' "$ST")" = "$before" ] || written="$written $v"
done
ok "snapshot and status leave state.json untouched" "$([ -z "$written" ] && echo 1 || echo 0)" "wrote:$written"

rm -f "$J" "$E" "$ST"
echo "  status: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))
else
skip "§2b status [core]" "core tier not selected (--gui)"
fi

# The listing IS the manifest: same keys, same order, same default.
if [ "$RUN_NONGUI" = 1 ]; then
section "§2c presets [core]"
pass=0; fail=0
ok(){ [ "$2" = 1 ] && { echo "  PASS $1"; pass=$((pass+1)); } || { echo "  FAIL $1 ($3)"; fail=$((fail+1)); }; }
J=tmp/qa-presets.json; E=tmp/qa-presets.err
$BIN presets >"$J" 2>"$E"; rc=$?
ok "exit 0, one line of JSON" \
   "$([ "$rc" = 0 ] && [ "$(wc -l <"$J" | tr -d ' ')" = 1 ] && plutil -convert json -o - - <"$J" >/dev/null 2>&1 && echo 1 || echo 0)" "rc=$rc got: $(cat "$J")"
n=$(plutil -extract presets raw -o - gifs/presets.json); want=""; i=0
while [ "$i" -lt "${n:-0}" ]; do
  want="$want\"key\":\"$(plutil -extract presets.$i.key raw -o - gifs/presets.json)\",\"title\":\"$(plutil -extract presets.$i.menuTitle raw -o - gifs/presets.json)\" "; i=$((i+1))
done
got=$(grep -Eo '"key":"[^"]+","title":"[^"]+"' "$J" | tr '\n' ' ')
dflt=$(plutil -extract defaultPreset raw -o - gifs/presets.json)
ok "keys, titles, order and default match presets.json" \
   "$([ -n "$want" ] && [ "$want" = "$got" ] && grep -q "\"default\":\"$dflt\"" "$J" && echo 1 || echo 0)" "want [$want] got [$got]"
# A read-only verb takes nothing: exit 1, reason on stderr, stdout left empty for the parser.
bad=""
for v in snapshot status presets; do
  $BIN $v --display value >"$J" 2>"$E"; rc=$?
  { [ "$rc" = 1 ] && [ ! -s "$J" ] && [ -s "$E" ]; } || bad="$bad $v(rc=$rc)"
done
ok "snapshot/status/presets refuse a companion flag with stdout empty" "$([ -z "$bad" ] && echo 1 || echo 0)" "bad:$bad"
rm -f "$J" "$E"
echo "  presets: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))
else
skip "§2c presets [core]" "core tier not selected (--gui)"
fi

# The release-tag hook's red/green cases, each a real `git push` into a throwaway bare repo.
if [ "$RUN_NONGUI" = 1 ]; then
section "§2d pre-push hook [core]"
tests/test-pre-push-hook.sh; rc=$?
[ "$rc" = 0 ] || { echo "  FAIL pre-push hook fixtures rc=$rc"; total_fail=$((total_fail+1)); }
else
skip "§2d pre-push hook [core]" "core tier not selected (--gui)"
fi

# --- §3 Launch lifecycle [gui] ---------------------------------------------
if [ "$RUN_GUI" = 1 ]; then
section "§3 launch lifecycle [gui — needs WindowServer]"
pass=0; fail=0
# STATE_FILE is redirected for every launch.
run(){ desc="$1"; allow="$2"; shift 2
  err=$(CO_AWAKE_STATE_FILE="$PWD/tmp/qa-lifecycle-state.json" \
        CO_AWAKE_EXIT_AFTER=0.4 "$@" 2>&1 >/dev/null); rc=$?
  un=$(echo "$err" | grep -v 'CO_AWAKE_EXIT_AFTER=' | { [ -n "$allow" ] && grep -v "$allow" || cat; } | grep -v '^$')
  [ "$rc" = 0 ] && [ -z "$un" ] && { echo "  PASS [$desc]"; pass=$((pass+1)); } || { echo "  FAIL [$desc] rc=$rc <<$un>>"; fail=$((fail+1)); }; }
run "default cpu/auto"         "" $BIN
run "load-source bogus"        "Unknown --load-source" $BIN --load-source bogus
# One forced-unavailable case: the hook is answered ahead of the per-source switch.
run "force-unavail -> cpu"     "unavailable on this machine" env CO_AWAKE_FORCE_UNAVAILABLE=gpu $BIN --load-source gpu
run "custom path + memory"     "" $BIN --preset "$GIF" --load-source memory
echo "  lifecycle: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# The no-jitter promise: the slot keeps its width while its content changes.
section "§3c status item geometry & stability [gui — needs WindowServer]"
pass=0; fail=0
SG="$PWD/tmp/qa-slots-state.json"
gk(){ [ "$2" = 1 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] $3"; fail=$((fail+1)); }; }
# The value must actually change for the width to be tested.
slots(){
  printf '{"version":1,"settings":{"displayMode":"value"}}' > "$SG"
  (sleep 3; exec yes) >/dev/null 2>&1 & load=$!
  CO_AWAKE_LOG_SLOTS=1 CO_AWAKE_STATE_FILE="$SG" \
    CO_AWAKE_EXIT_AFTER=7 $BIN --load-source cpu 2>&1 | grep '^SLOTS'
  kill "$load" 2>/dev/null; wait "$load" 2>/dev/null
}
geom(){ awk '
  { n=split($0, f, /[][]/); icon=f[2];
    split(icon, i, /[ =]/);
    ix=i[2]+0; iw=i[4]+0;
    if (ix == 0) next;
    ticks++;
    if (widths != "" && widths != iw) bad_width++;
    widths = iw;
    if (index($0, "label=\"") > 0) { t=$0; sub(/.*label="/, "", t); sub(/".*/, "", t); seen[t]=1 }
  }
  END { texts=0; for (t in seen) texts++;
        print (ticks >= 2) ? 1 : 0, ticks, texts, bad_width+0, widths }' ; }
out=$(slots | geom)
set -- $out
gk "slot width constant while the value changes (${3:-0} distinct readings, slot ${5:-?}pt)" \
   "$([ "${4:-1}" = 0 ] && [ "${3:-0}" -ge 2 ] && echo 1 || echo 0)" "width_changes=${4:-0} raw=$out"

out_trace=$(CO_AWAKE_LOG_SLOTS=1 CO_AWAKE_EXIT_AFTER=5 $BIN --display trace 2>&1 | grep '^SLOTS' | geom)
set -- $out_trace
gk "trace slot width constant across ticks (slot ${5:-?}pt)" \
   "$([ "${4:-1}" = 0 ] && [ "${2:-0}" -ge 2 ] && echo 1 || echo 0)" "width_changes=${4:-0} raw=$out_trace"

# A windowed hold shows its countdown beside the reading.
out=$(CO_AWAKE_LOG_SLOTS=1 CO_AWAKE_STATE_FILE="$SG" CO_AWAKE_EXIT_AFTER=3 $BIN --load-source cpu --keep-awake 30m --display value 2>&1 | grep '^SLOTS' | tail -1)
lbl=$(echo "$out" | sed -n 's/.*label="\(.*\)".*/\1/p')
gk "countdown displayed beside telemetry when display=value" \
   "$([ -n "$lbl" ] && echo "$lbl" | grep -qE 'CPU .* (29|30):[0-9]{2}' && echo 1 || echo 0)" "got: $lbl"

out=$(CO_AWAKE_LOG_SLOTS=1 CO_AWAKE_EXIT_AFTER=2 $BIN --keep-awake on 2>&1 | grep '^SLOTS' | tail -1)
lbl=$(echo "$out" | sed -n 's/.*label="\(.*\)".*/\1/p')
gk "indefinite keep-awake shows no countdown on the bar" \
   "$([ -n "$lbl" ] && ! echo "$lbl" | grep -qE '[0-9]{2}:[0-9]{2}' && echo 1 || echo 0)" "got: $lbl"

rm -f "$SG"
echo "  slot geometry: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# Whether `caffeinate` actually runs under each power state (FORCE_BATTERY pins the read).
section "§3a Keep Awake battery conditions [gui — needs WindowServer]"
pass=0; fail=0
ka(){ desc="$1"; force="$2"; expect="$3"; shift 3  # expect: run | paused; rest = extra app args
  rm -f ./tmp/qa-ka-state.json
  CO_AWAKE_STATE_FILE="$PWD/tmp/qa-ka-state.json" \
  CO_AWAKE_FORCE_BATTERY="$force" \
  CO_AWAKE_EXIT_AFTER=1.2 \
    $BIN --keep-awake 30m "$@" >/dev/null 2>&1 &
  kapid=$!
  sleep 0.5
  got=paused
  # Match the child by its `-w <pid>` signature, never by name.
  pgrep -fl caffeinate 2>/dev/null | grep -q -- "-w $kapid" && got=run
  if [ "$got" = "$expect" ]; then echo "  PASS [$desc]"; pass=$((pass+1))
  else echo "  FAIL [$desc] force=$force expect=$expect got=$got"; fail=$((fail+1)); fi
  wait "$kapid" 2>/dev/null
  if pgrep -fl caffeinate 2>/dev/null | grep -q -- "-w $kapid"; then
    echo "  FAIL [$desc: leaked caffeinate for dead pid $kapid]"; fail=$((fail+1)); fi; }
ka "healthy charge -> holds"        50:battery run
ka "on AC at 15% -> holds"          15:ac      run
ka "at 20% boundary -> releases"    20:battery paused
# The band is the live setting, not the default: the default would hold at 25%.
ka "threshold 30 -> 25% releases"   25:battery paused --battery-threshold 30
ka "threshold off -> 15% holds"     15:battery run    --battery-threshold off
# The 5% floor, the only case that observes it: with the band off nothing else releases.
ka "threshold off -> 4% releases"   4:battery  paused --battery-threshold off
# The band is battery-only: a 100% threshold on AC holds.
ka "threshold 100 on AC -> holds"   50:ac      run    --battery-threshold 100
# A decimal is refused, not read as a fraction: 0.50 misread as 50% would release at 30%.
ka "decimal refused -> default"     30:battery run    --battery-threshold 0.50
# Clamp, not reject: 2 -> 6% releases at 6% (unclamped 2% would hold), above the 5% floor.
ka "threshold 2 clamps up to 6%"    6:battery  paused --battery-threshold 2
rm -f ./tmp/qa-ka-state.json
echo "  keep-awake conditions: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# --keep-awake arms without a click, so the whole window contract is scriptable.
section "§3f Keep Awake launch arming [gui — needs WindowServer]"
pass=0; fail=0
ST="$PWD/tmp/qa-arm-state.json"; ERR=./tmp/qa-arm-err.txt
ck(){ if [ "$2" = EMPTY ]; then [ -z "$3" ] && r=0 || r=1; else case "$3" in *"$2"*) r=0;; *) r=1;; esac; fi
  [ $r = 0 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] want [$2] got [${3:-<empty>}]"; fail=$((fail+1)); }; }
# Launch, capture the caffeinate child bound to THIS app (by -w pid, never by name), wait for its exit.
arm(){ CO_AWAKE_STATE_FILE="$ST" CO_AWAKE_FORCE_BATTERY="${FORCE:-100:ac}" \
         CO_AWAKE_EXIT_AFTER=1.2 $BIN --no-update-check "$@" >/dev/null 2>"$ERR" & app=$!
       sleep 0.5; CHILD=$(pgrep -fl caffeinate 2>/dev/null | grep -- "-w $app" || true); wait $app; }

rm -f "$ST"; arm --keep-awake 1h30m;  ck "1h30m arms -t 5400"     "-t 5400" "$CHILD"
rm -f "$ST"; arm --keep-awake 99h;    ck "clamped to 24h"         "-t 86400" "$CHILD"
rm -f "$ST"; arm --keep-awake on;     ck "on = no -t"             "-di -w"  "$CHILD"
rm -f "$ST"; arm;                     ck "absent = no child"      EMPTY     "$CHILD"
# Launch degrades, never fails: a bad value warns and arms nothing.
rm -f "$ST"; arm --keep-awake banana; ck "bad value: no child, warns" "Unrecognized --keep-awake" "$([ -z "$CHILD" ] && cat "$ERR")"
# Flag over env: one function (fromEnvironment) serves every variable.
rm -f "$ST"; CO_AWAKE_KEEP_AWAKE=45m arm --keep-awake 10m; ck "flag beats env" "-t 600" "$CHILD"
# Each Public API env var takes effect on its own (D14).
envbad=""
for kv in "CO_AWAKE_PRESET=horse-black:settings.preset:horse-black" "CO_AWAKE_LOAD_SOURCE=memory:settings.loadSource:memory" "CO_AWAKE_BATTERY_THRESHOLD=10:settings.batteryThreshold:0.1"; do
  assign=${kv%%:*}; rest=${kv#*:}; key=${rest%%:*}; want=${rest#*:}
  rm -f "$ST"; env "$assign" CO_AWAKE_STATE_FILE="$ST" CO_AWAKE_EXIT_AFTER=0.4 $BIN --no-update-check >/dev/null 2>&1
  got=$(plutil -extract "$key" raw -o - "$ST" 2>/dev/null)
  [ "$got" = "$want" ] || awk -v g="$got" -v w="$want" 'BEGIN{exit !(g ~ /^[0-9.]+$/ && g-w < 0.0005 && w-g < 0.0005)}' \
    || envbad="$envbad ${assign%%=*}(got=${got:-none})"
done
rm -f "$ST"; CO_AWAKE_KEEP_AWAKE=45m arm; echo "$CHILD" | grep -q -- '-t 2700' || envbad="$envbad CO_AWAKE_KEEP_AWAKE"
# Round trip: the REMAINDER resumes, never a fresh 1800 (an absolute deadline is persisted).
rm -f "$ST"; arm --keep-awake 30m
arm; secs=$(echo "$CHILD" | sed -n 's/.*-t \([0-9]*\).*/\1/p')
[ -n "$secs" ] && [ "$secs" -gt 1700 ] && [ "$secs" -lt 1800 ] \
  && { echo "  PASS [resumes remainder (-t $secs, not 1800)]"; pass=$((pass+1)); } \
  || { echo "  FAIL [resumes remainder] got '${secs:-none}', want 1700<x<1800"; fail=$((fail+1)); }
arm --keep-awake off;                 ck "explicit flag suppresses saved window" EMPTY "$CHILD"
# Saved states that must NOT come back.
printf '{"version":1,"keepAwake":{"enabled":true,"deadline":"2020-01-01T00:00:00Z"}}' > "$ST"
arm; ck "elapsed window not restored"   EMPTY "$CHILD"
printf '{"version":1,"keepAwake":{"enabled":true}}' > "$ST"
arm; ck "saved indefinite not restored" EMPTY "$CHILD"   # no stopping condition; also keeps pid bindings unrestored
# A file that fails to decode is no saved state.
printf 'x' > "$ST"
arm; rc=$?
ck "undecodable file: no child"  EMPTY "$CHILD"
ck "undecodable file: silent"    EMPTY "$(grep -v CO_AWAKE_EXIT_AFTER "$ERR")"
ck "undecodable file: defaults rewritten (both blocks, threshold 0.2)" '"batteryThreshold" : 0.2' \
   "$(grep -q '"keepAwake"' "$ST" && grep -q '"settings"' "$ST" && cat "$ST")"
# Natural expiry ends the intent, or the window would resume forever.
rm -f "$ST"
CO_AWAKE_STATE_FILE="$ST" CO_AWAKE_EXIT_AFTER=7 $BIN --no-update-check \
  --keep-awake 3s >/dev/null 2>&1 & app=$!; sleep 4
ck "window released itself" EMPTY "$(pgrep -fl caffeinate 2>/dev/null | grep -- "-w $app" || true)"
wait $app; ck "expiry persisted enabled:false" '"enabled" : false' "$(cat "$ST")"

# Condition-suspend keeps intent: no child on a low battery, deadline persisted, remainder resumes on AC.
rm -f "$ST"
FORCE=15:battery; arm --keep-awake 30m; FORCE=
ck "low battery: no child, intent persisted" '"enabled" : true' "$([ -z "$CHILD" ] && cat "$ST")"
arm
secs=$(echo "$CHILD" | sed -n 's/.*-t \([0-9]*\).*/\1/p')
[ -n "$secs" ] && [ "$secs" -gt 1700 ] && [ "$secs" -lt 1800 ] \
  && { echo "  PASS [condition-suspend resumes remainder on AC (-t $secs)]"; pass=$((pass+1)); } \
  || { echo "  FAIL [condition-suspend resumes remainder on AC] got '${secs:-none}'"; fail=$((fail+1)); }
# --keep-awake-pid: a hold ended by an event.
sleep 600 >/dev/null 2>&1 & TPID=$!
rm -f "$ST"; arm --keep-awake-pid 999999
                                         ck "dead pid: no child, warns" "Unrecognized --keep-awake-pid" "$([ -z "$CHILD" ] && cat "$ERR")"
# The pid variable binds the hold to that pid (bound_pid on LOG_AWAKE), not an indefinite one.
rm -f "$ST"
CO_AWAKE_KEEP_AWAKE_PID=$TPID CO_AWAKE_STATE_FILE="$ST" CO_AWAKE_FORCE_BATTERY=100:ac CO_AWAKE_LOG_AWAKE=1 \
  CO_AWAKE_EXIT_AFTER=3 $BIN --no-update-check >/dev/null 2>"$ERR"
grep -q "bound_pid=$TPID" "$ERR" || envbad="$envbad CO_AWAKE_KEEP_AWAKE_PID"
ck "each env var takes effect (PRESET, LOAD_SOURCE, BATTERY_THRESHOLD, KEEP_AWAKE, KEEP_AWAKE_PID)" EMPTY "$envbad"
# The pid is the more specific intent: it beats a window (no -t) and says so.
rm -f "$ST"; arm --keep-awake 30m --keep-awake-pid $TPID
                                         ck "pid beats a window"      "-di -w" "$(echo "$CHILD" | grep -v -- '-t ')"
                                         ck "collision warns" "overrides --keep-awake" "$(cat "$ERR")"
# The battery band applies to a bound hold like any other.
FORCE=15:battery; rm -f "$ST"; arm --keep-awake-pid $TPID; FORCE=
                                         ck "low battery releases a bound hold" EMPTY "$CHILD"
# Never resumed after a relaunch: pids are recycled.
rm -f "$ST"; arm --keep-awake-pid $TPID
arm;                                     ck "binding not resumed"       EMPTY "$CHILD"
kill $TPID 2>/dev/null; wait $TPID 2>/dev/null

# The release: the hold names its pid while it runs; the pid's exit ends hold and intent.
rm -f "$ST"
sleep 3 >/dev/null 2>&1 & TSHORT=$!
CO_AWAKE_STATE_FILE="$ST" CO_AWAKE_FORCE_BATTERY=100:ac CO_AWAKE_LOG_AWAKE=1 CO_AWAKE_EXIT_AFTER=9 $BIN --no-update-check --keep-awake-pid $TSHORT >/dev/null 2>"$ERR" & app=$!
sleep 2.5
ck "holds while the target runs, naming it" "bound_pid=$TSHORT" \
   "$(pgrep -fl caffeinate 2>/dev/null | grep -q -- "-w $app" && cat "$ERR")"
sleep 3
held=$(pgrep -fl caffeinate 2>/dev/null | grep -- "-w $app" || true)
wait $app
ck "target exit releases the hold and ends the intent" '"enabled" : false' \
   "$([ -z "$held" ] && grep -q 'bound_pid=0' "$ERR" && cat "$ST")"

# An unwritable state location must not cost the user the feature.
mkdir -p tmp/qa-ro && chmod 500 tmp/qa-ro
CO_AWAKE_STATE_FILE="$PWD/tmp/qa-ro/s.json" CO_AWAKE_EXIT_AFTER=2.0 $BIN \
  --no-update-check --keep-awake 5m >/dev/null 2>&1 & app=$!; sleep 0.8
ck "read-only state dir still arms" "-t 300" "$(pgrep -fl caffeinate 2>/dev/null | grep -- "-w $app" || true)"
wait $app; ck "read-only state dir exits 0" 0 "$?"
chmod 700 tmp/qa-ro; rm -rf tmp/qa-ro
rm -f "$ST" "$ERR"
echo "  keep-awake arming: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# Settings survive a relaunch, asserted on what the single writer REWRITES at termination.
section "§3b settings persistence [gui — needs WindowServer]"
pass=0; fail=0
SF="$PWD/tmp/qa-settings-state.json"
sp(){ desc="$1"; expect="$2"; shift 2
  CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 "$@" >/dev/null 2>&1; rc=$?
  got=$(sed -n 's/.*"displayMode" *: *"\([a-z]*\)".*/\1/p' "$SF" 2>/dev/null)
  if [ "$rc" = 0 ] && [ "$got" = "$expect" ]; then echo "  PASS [$desc]"; pass=$((pass+1))
  else echo "  FAIL [$desc] rc=$rc expect=$expect got=${got:-<none>}"; fail=$((fail+1)); fi; }
rm -f "$SF"
CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 $BIN --display value >/dev/null 2>&1
sp "display mode restored on relaunch"  value  $BIN
# An unrecognized mode restores nothing, and the keepAwake block survives the settings write.
printf '{"version":1,"settings":{"displayMode":"unknown"},"keepAwake":{"enabled":false}}' > "$SF"
sp "unknown mode -> launch default"    gif    $BIN
grep -q '"enabled" : false' "$SF" \
  && { echo "  PASS [keepAwake block survives a settings write]"; pass=$((pass+1)); } \
  || { echo "  FAIL [keepAwake block survives a settings write]"; fail=$((fail+1)); }
# A bad display value, from the flag or the env, warns and degrades to gif at launch (D13).
bad=""
for form in flag env; do
  rm -f "$SF"
  if [ "$form" = flag ]; then err=$(CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 $BIN --display bogus 2>&1 >/dev/null); rc=$?
  else err=$(CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 env CO_AWAKE_DISPLAY=bogus $BIN 2>&1 >/dev/null); rc=$?; fi
  got=$(sed -n 's/.*"displayMode" *: *"\([a-z]*\)".*/\1/p' "$SF" 2>/dev/null)
  { [ "$rc" = 0 ] && echo "$err" | grep -q 'Unknown display mode' && [ "$got" = gif ]; } || bad="$bad $form(rc=$rc got=${got:-none})"
done
[ -z "$bad" ] && { echo "  PASS [bad --display / CO_AWAKE_DISPLAY warns and degrades to gif]"; pass=$((pass+1)); } \
  || { echo "  FAIL [bad display value should warn and degrade to gif]:$bad"; fail=$((fail+1)); }
# The threshold's unit differs by surface: the CLI takes whole percents, the file stores the fraction.
bt(){ desc="$1"; expect="$2"; shift 2
  CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 "$@" >/dev/null 2>&1; rc=$?
  got=$(sed -n 's/.*"batteryThreshold" *: *\([0-9.]*\).*/\1/p' "$SF" 2>/dev/null)
  if [ "$rc" = 0 ] && [ "$got" = "$expect" ]; then echo "  PASS [$desc]"; pass=$((pass+1))
  else echo "  FAIL [$desc] rc=$rc expect=$expect got=${got:-<none>}"; fail=$((fail+1)); fi; }
rm -f "$SF"
CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 $BIN --battery-threshold 10 >/dev/null 2>&1
bt "threshold 10 restored as 0.1"     0.1 $BIN
# `off` is a value (0): a dropped restore would reinstate the 20% default, a policy change.
CO_AWAKE_STATE_FILE="$SF" CO_AWAKE_EXIT_AFTER=0.4 $BIN --battery-threshold off >/dev/null 2>&1
bt "off restored, not re-defaulted"   0   $BIN
# An empty env value is absent, not a value (fromEnvironment); here a wrong read changes policy.
bt "empty env != a value"             0   env CO_AWAKE_BATTERY_THRESHOLD= $BIN
# The state file is untrusted input: an out-of-range value is clamped on its own restore path.
printf '{"version":1,"settings":{"batteryThreshold":999}}' > "$SF"
bt "out-of-range file value clamped"  1   $BIN
rm -f "$SF"
echo "  settings persistence: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# The read side of sleep (R13): which OTHER processes hold a sleep assertion.
section "§3d other sleep assertions [gui — needs WindowServer]"
pass=0; fail=0
PROBE=./tmp/assert-probe
AS="$PWD/tmp/qa-assert-state.json"    # every launch here is state-redirected: case 3 arms a window
ak(){ [ "$2" = 1 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] $3"; fail=$((fail+1)); }; }
if ! swiftc -O tests/hold-assertion.swift -o "$PROBE" 2>&1; then
  ak "assertion fixture builds" 0 "swiftc failed"
else
  # A real foreign holder is listed; structural noise (powerd, UserIsActive) never is.
  "$PROBE" 6 & probe_pid=$!
  out=$(CO_AWAKE_LOG_ASSERTIONS=1 CO_AWAKE_STATE_FILE="$AS" \
        CO_AWAKE_EXIT_AFTER=6 $BIN 2>&1 | grep '^ASSERTIONS')
  wait $probe_pid 2>/dev/null
  ak "a real foreign holder is listed by owner + type" \
     "$(echo "$out" | grep -q '\[assert-probe: PreventUserIdleSystemSleep x1\]' && echo 1 || echo 0)" \
     "got: $(echo "$out" | tail -1)"
  ak "structural noise filtered (no powerd, no UserIsActive)" \
     "$(echo "$out" | grep -qE 'powerd|UserIsActive' && echo 0 || echo 1)" \
     "got: $(echo "$out" | grep -E 'powerd|UserIsActive' | head -1)"

  # Our own caffeinate is excluded: own=2 armed (-di holds two), own=0 unarmed.
  own(){ rm -f "$AS"
    CO_AWAKE_LOG_ASSERTIONS=1 CO_AWAKE_STATE_FILE="$AS" \
      CO_AWAKE_EXIT_AFTER=5 $BIN "$@" 2>&1 | grep '^ASSERTIONS' | tail -1; }
  armed=$(own --keep-awake 30m); idle=$(own)
  ak "own caffeinate excluded: own=2 armed (-di holds two), own=0 unarmed" \
     "$(echo "$armed" | grep -qE ' own=2( |$)' && echo "$idle" | grep -qE ' own=0( |$)' && echo 1 || echo 0)" "armed: $armed | unarmed: $idle"

fi
rm -f "$PROBE" "$AS"
echo "  other sleep assertions: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# whether the app reports that THIS MAC is held awake, by anyone — not just by its own child.
section "§3e machine sleep-hold state [gui — needs WindowServer]"
pass=0; fail=0
PROBE=./tmp/assert-probe
AW="$PWD/tmp/qa-awake-state.json"
mk(){ [ "$2" = 1 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] $3"; fail=$((fail+1)); }; }
awake(){ rm -f "$AW"
  CO_AWAKE_LOG_AWAKE=1 CO_AWAKE_STATE_FILE="$AW" \
    CO_AWAKE_EXIT_AFTER="$1" $BIN "${@:2}" 2>&1 | grep '^AWAKE'; }
if ! swiftc -O tests/hold-assertion.swift -o "$PROBE" 2>&1; then
  mk "assertion fixture builds" 0 "swiftc failed"
else
  # A foreign DISPLAY holder reads as held awake.
  "$PROBE" 7 --display --timeout 90 & probe_pid=$!
  out=$(awake 6)
  last=$(echo "$out" | tail -1)
  # `tint=foreign` rides along here rather than in a case of its own.
  mk "a foreign display hold reads as held awake, in the foreign tone, on a split line" \
     "$(echo "$last" | grep -q 'hold=foreign .*display=1 .*bar=split tint=foreign' && echo 1 || echo 0)" "got: $last"
  wait $probe_pid 2>/dev/null

  # Our OWN window: attributed to this app, with the countdown, and it must DECREMENT.
  out=$(awake 7 --keep-awake 30m)
  mk "our own hold is attributed to this app, in the full tone, on a solid line" \
     "$(echo "$out" | tail -1 | grep -qE 'hold=(own|both) .*bar=solid tint=own row="Mac held awake — this app · ' && echo 1 || echo 0)" \
     "got: $(echo "$out" | tail -1)"
  counts=$(echo "$out" | grep -o 'this app · [0-9:]*' | sort -u | wc -l | tr -d ' ')
  mk "its countdown decrements across ticks ($counts distinct readings)" \
     "$([ "${counts:-0}" -ge 2 ] && echo 1 || echo 0)" "raw:\n$out"

  # A paused hold beside a foreign display hold reads foreign: the machine is reported before us.
  export CO_AWAKE_FORCE_BATTERY=15:battery
  "$PROBE" 7 --display --timeout 90 & probe_pid=$!
  last=$(awake 5 --keep-awake 30m | tail -1)
  wait $probe_pid 2>/dev/null
  unset CO_AWAKE_FORCE_BATTERY
  mk "a foreign display hold outranks our pause (split line, foreign tone)" \
     "$(echo "$last" | grep -q 'paused=1 .*bar=split tint=foreign' && echo 1 || echo 0)" "got: $last"
fi
rm -f "$PROBE" "$AW"
echo "  machine sleep-hold state: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# CADisplayLink game loop running state and display mode behavior, asserted through CO_AWAKE_LOG_ANIMATION=1.
section "§3g animation driver & display modes [gui — needs WindowServer]"
pass=0; fail=0
fk(){ [ "$2" = 1 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] $3"; fail=$((fail+1)); }; }

# Non-gif display modes stop the driver entirely.
stopped=""
for m in trace value; do
  a=$(CO_AWAKE_LOG_ANIMATION=1 CO_AWAKE_EXIT_AFTER=3 $BIN --display $m 2>&1 | grep '^ANIM')
  { [ -n "$a" ] && ! echo "$a" | grep -vq 'running=0'; } || stopped="$stopped $m"
done
fk "game loop stops in trace and value modes" "$([ -z "$stopped" ] && echo 1 || echo 0)" "still running in:$stopped"

# The load-adaptive speed contract.
FP_ST="$PWD/tmp/qa-fp-state.json"
sample_bat() {
  out=$(CO_AWAKE_STATE_FILE="$FP_ST" CO_AWAKE_FORCE_BATTERY="${1}:ac" CO_AWAKE_LOG_ANIMATION=1 \
        CO_AWAKE_EXIT_AFTER=2.5 $BIN --preset horse-white --display trace --load-source battery 2>&1 \
        | grep '^ANIM' | tail -1)
  rm -f "$FP_ST"
  echo "$out" | sed -nE 's/.*usage=([0-9.]+) speed=([0-9.]+) barH=([0-9.]+).*/\1 \2 \3/p'
}
set -- $(sample_bat 0) $(sample_bat 10) $(sample_bat 54) $(sample_bat 100)
fk "0% -> 10% -> 54% -> 100% rises monotonically in usage, bar and speed (10% taller than 0%)" \
   "$([ "$#" -eq 12 ] && awk -v u0="$1" -v s0="$2" -v b0="$3" -v u10="$4" -v s10="$5" -v b10="$6" \
      -v u54="$7" -v s54="$8" -v b54="$9" -v u100="${10}" -v s100="${11}" -v b100="${12}" \
      'BEGIN { exit !(u0 < u10 && u10 < u54 && u54 < u100 && b0 < b10 && b10 < b54 && b54 < b100 &&
                      s0 < s10 && s10 < s54 && s54 <= s100) }' && echo 1 || echo 0)" "got: $*"

echo "  animation driver & display modes: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# The temperature row names kernel throttling, apart from this app's own self-throttle (red line 4).
section "§3i kernel thermal pressure [gui — needs WindowServer]"
pass=0; fail=0
tk(){ [ "$2" = 1 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] $3"; fail=$((fail+1)); }; }
# Every run here gets a throwaway state file.
TH_ST="$PWD/tmp/qa-thermal-state.json"
rm -f "$TH_ST"
# $1 is the forced level ("" = no override, the real read); the rest are app flags.
th(){ lvl=$1; shift; env CO_AWAKE_FORCE_THERMAL="$lvl" CO_AWAKE_LOG_THERMAL=1 \
        CO_AWAKE_STATE_FILE="$TH_ST" \
        CO_AWAKE_EXIT_AFTER=4 $BIN "$@" 2>&1 | grep '^THERMAL' | tail -1; }

base=$(th "" --load-source temperature)
if [ -z "$base" ] || ! echo "$base" | grep -q 'source=temperature'; then
  echo "  NOTE [no die-temperature sensor on this machine (VM or Intel Mac) — launch fell back to cpu]"
else
  # The live thermal line has its schema; severity is not asserted (a hot machine is legitimate).
  tk "live thermal line has the expected schema" \
     "$(echo "$base" | grep -qE 'pressure=(nominal|fair|serious|critical) throttling=(true|false) source=temperature row=".+" app=".+"' && echo 1 || echo 0)" \
     "got: $base"

  # Throttling replaces the sensor count rather than extending the row to a third clause.
  ser=$(th serious --load-source temperature)
  tk "serious annotates the temperature row and drops the sensor count" \
     "$(echo "$ser" | grep -q 'row=".*· Thermal Throttling"' && ! echo "$ser" | grep -q 'sensors"' && echo 1 || echo 0)" \
     "got: $ser"

  # `fair` is headroom narrowing, not throttling — annotating there would cry wolf on a warm Mac.
  fair=$(th fair --load-source temperature)
  tk "fair does not annotate" \
     "$(echo "$fair" | grep -q 'throttling=false' && ! echo "$fair" | grep -q 'Thermal Throttling"' && echo 1 || echo 0)" \
     "got: $fair"

  # Display-only contract: forcing the level must move the usage row and NOTHING else.
  if echo "$base" | grep -q 'app="hidden"'; then
    crit=$(th critical --load-source temperature)
    tk "forced level annotates the row without moving the app's self-throttle decision" \
       "$(echo "$crit" | grep -q 'throttling=true' && echo "$crit" | grep -q 'app="hidden"' && echo 1 || echo 0)" \
       "got: $crit"
  else
    echo "  NOTE [this machine is genuinely under thermal/power pressure — the display-only contract"
    echo "        cannot be isolated from a real self-throttle here; rerun on a calm machine]"
  fi
fi

# No die sensor: the source is disabled and the launch falls back.
unavail=$(env CO_AWAKE_FORCE_UNAVAILABLE=temperature CO_AWAKE_FORCE_THERMAL=critical \
           CO_AWAKE_LOG_THERMAL=1 CO_AWAKE_STATE_FILE="$TH_ST" \
           CO_AWAKE_EXIT_AFTER=4 $BIN --load-source temperature 2>&1 \
           | grep '^THERMAL' | tail -1)
tk "forced-unavailable temperature falls back without an orphan annotation" \
   "$(echo "$unavail" | grep -q 'source=cpu' && ! echo "$unavail" | grep -q 'Thermal Throttling"' && echo 1 || echo 0)" \
   "got: $unavail"

rm -f "$TH_ST"
echo "  kernel thermal pressure: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# The half §2b cannot reach: whether the flag really reports the PROCESS.
section "§3j status against a live instance [gui — needs WindowServer]"
pass=0; fail=0
sk(){ [ "$2" = 1 ] && { echo "  PASS $1"; pass=$((pass+1)); } || { echo "  FAIL $1 ($3)"; fail=$((fail+1)); }; }
SS="$PWD/tmp/qa-status-live.json"

rm -f "$SS"
CO_AWAKE_STATE_FILE="$SS" CO_AWAKE_FORCE_BATTERY=100:ac \
  CO_AWAKE_EXIT_AFTER=6 $BIN --no-update-check --keep-awake 30m >/dev/null 2>&1 & app=$!
sleep 2
out=$(CO_AWAKE_STATE_FILE="$SS" $BIN status 2>/dev/null)
sk "reports the running instance by pid" \
   "$(echo "$out" | grep -q "\"running\":true,\"pid\":$app," && echo 1 || echo 0)" "want pid=$app got: $out"
rem=$(echo "$out" | sed -n 's/.*"remaining_s":\([0-9]*\).*/\1/p')
sk "a timed window reports its remainder (${rem:-none}s)" \
   "$([ -n "$rem" ] && [ "$rem" -gt 1700 ] && [ "$rem" -le 1800 ] && echo 1 || echo 0)" "got: $out"
wait $app

# An indefinite hold has no remaining time, so the key is ABSENT rather than 0.
rm -f "$SS"
CO_AWAKE_STATE_FILE="$SS" CO_AWAKE_FORCE_BATTERY=100:ac \
  CO_AWAKE_EXIT_AFTER=6 $BIN --no-update-check --keep-awake on >/dev/null 2>&1 & app=$!
sleep 2
out=$(CO_AWAKE_STATE_FILE="$SS" $BIN status 2>/dev/null)
sk "an indefinite hold reports active with no remaining_s" \
   "$(echo "$out" | grep -q '"active":true' && ! echo "$out" | grep -q 'remaining_s' && echo 1 || echo 0)" "got: $out"
wait $app

# The instance is gone; its saved intent is not.
out=$(CO_AWAKE_STATE_FILE="$SS" $BIN status 2>/dev/null)
sk "a departed instance reports running:false, not its stale intent" \
   "$([ "$out" = '{"running":false}' ] && echo 1 || echo 0)" "state=[$(cat "$SS" 2>/dev/null | tr -d ' \n')] got: $out"

rm -f "$SS"
echo "  status (live): passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# With an instance up, `start` changes it instead of adding a second one.
section "§3k idempotent start against a live instance [gui — needs WindowServer]"
pass=0; fail=0
SK="$PWD/tmp/qa-start-live"; rm -rf "$SK"; mkdir -p "$SK"
export CO_AWAKE_STATE_FILE="$SK/state.json" CO_AWAKE_FORCE_BATTERY=100:ac
setting(){ plutil -extract "$1" raw -o - "$SK/state.json" 2>/dev/null; }
count(){ pgrep -U "$(id -u)" -f "${BIN##*/}( |$)" | wc -l | tr -d ' '; }
CO_AWAKE_EXIT_AFTER=12 $BIN --no-update-check --preset horse-black >/dev/null 2>&1 & app=$!
sleep 2
# Expected lines built first: bash 3.2 splits an escaped quote inside "$(…)" into separate words.
forwarded="{\"action\":\"forwarded\",\"pid\":$app}"; unchanged="{\"action\":\"unchanged\",\"pid\":$app}"
out=$($BIN --display value 2>/dev/null); rc=$?; sleep 0.6
sk "a setting reaches the running instance" \
   "$([ "$rc" = 0 ] && [ "$out" = "$forwarded" ] && [ "$(setting settings.displayMode)" = value ] && echo 1 || echo 0)" \
   "rc=$rc out=$out displayMode=$(setting settings.displayMode)"
out=$($BIN 2>/dev/null); rc=$?
sk "no settings: unchanged, and still one instance" \
   "$([ "$rc" = 0 ] && [ "$out" = "$unchanged" ] && [ "$(count)" = 1 ] && echo 1 || echo 0)" "rc=$rc out=$out count=$(count)"
# All or nothing: a launch-only flag is refused, and the setting beside it is not applied either.
before=$(md5 -q "$SK/state.json")
$BIN --no-update-check --display trace >/dev/null 2>&1; rc=$?; sleep 0.6
sk "a launch-only flag is refused and nothing changes" \
   "$([ "$rc" = 1 ] && [ "$(md5 -q "$SK/state.json")" = "$before" ] && echo 1 || echo 0)" "rc=$rc"
# Strict where a launch degrades: a bad value is refused before anything is spooled or signalled.
$BIN --load-source bogus >/dev/null 2>&1; rc=$?; $BIN --display bogus >/dev/null 2>&1; rcd=$?
sk "a bad value is refused before anything is sent" \
   "$([ "$rc" = 1 ] && [ "$rcd" = 1 ] && [ -z "$(ls -A "$SK/intents" 2>/dev/null)" ] && echo 1 || echo 0)" "rc=$rc spool=$(ls -A "$SK/intents" 2>/dev/null)"
# Three forwards at once: each owns its spool file, so none can overwrite another's.
$BIN --display trace >/dev/null 2>&1 & f1=$!; $BIN --keep-awake 30m >/dev/null 2>&1 & f2=$!
$BIN --battery-threshold 30 >/dev/null 2>&1 & f3=$!; wait $f1 $f2 $f3; sleep 0.8
sk "concurrent forwards all land" \
   "$([ "$(setting settings.displayMode)" = trace ] && [ "$(setting keepAwake.enabled)" = true ] && awk -v t="$(setting settings.batteryThreshold)" 'BEGIN{exit !(t+0 > 0.299 && t+0 < 0.301)}'  && echo 1 || echo 0)" \
   "display=$(setting settings.displayMode) keepAwake=$(setting keepAwake.enabled) threshold=$(setting settings.batteryThreshold)"
wait $app
# A forward that lands while the instance is still booting.
rm -rf "$SK"; mkdir -p "$SK"
CO_AWAKE_EXIT_AFTER=4 $BIN --no-update-check --preset horse-black >/dev/null 2>&1 & app=$!
sleep 0.05; $BIN --display value >/dev/null 2>&1; sleep 2
sk "a forward into a booting instance is applied, and it survives" \
   "$(kill -0 $app 2>/dev/null && [ "$(setting settings.displayMode)" = value ] && echo 1 || echo 0)" "displayMode=$(setting settings.displayMode)"
wait $app
# a booting instance must never adopt a YOUNGER process of its own name as the resident.
rm -rf "$SK"; mkdir -p "$SK"
state_of(){ ps -p "$1" -o state= 2>/dev/null | tr -d ' '; }
CO_AWAKE_EXIT_AFTER=6 sh -c 'kill -STOP $$; exec "$@"' sh $BIN --no-update-check --preset horse-black >/dev/null 2>&1 & app=$!
for _ in $(seq 50); do case "$(state_of $app)" in T*) break ;; esac; sleep 0.02; done
$BIN snapshot >/dev/null 2>&1 & young=$!
for _ in $(seq 100); do ps -p $young -o comm= 2>/dev/null | grep -q "${BIN##*/}\$" && break; sleep 0.005; done
kill -STOP $young 2>/dev/null
if case "$(state_of $app)" in T*) true ;; *) false ;; esac \
   && case "$(state_of $young)" in T*) true ;; *) false ;; esac \
   && ps -p $young -o comm= 2>/dev/null | grep -q "${BIN##*/}\$"; then
  kill -CONT $app; sleep 3
  spool=$(ls -A "$SK/intents" 2>/dev/null)
  sk "a booting instance does not forward to a younger process of its own name (R32)" \
     "$(kill -0 $app 2>/dev/null && [ -z "$spool" ] && echo 1 || echo 0)" \
     "victim alive=$(kill -0 $app 2>/dev/null && echo yes || echo no) spool=$spool"
else
  echo "  NOTE [R32 case could not freeze both processes (victim=$(state_of $app) young=$(state_of $young)); not observed]"
  kill -CONT $app 2>/dev/null
fi
kill -CONT $young 2>/dev/null; wait $young 2>/dev/null
wait $app
export CO_AWAKE_STATE_FILE="$QA_DEFAULT_STATE"; unset CO_AWAKE_FORCE_BATTERY
rm -rf "$SK"
echo "  start (live): passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# Unknown preset: cold start degrades to the default (persisted); a forward exits 1 and changes nothing.
section "§3l unknown preset keyword [gui — needs WindowServer]"
pass=0; fail=0
RP="$PWD/tmp/qa-unknown-preset"; rm -rf "$RP"; mkdir -p "$RP"
preset(){ plutil -extract settings.preset raw -o - "$RP/state.json" 2>/dev/null; }
err=$(CO_AWAKE_STATE_FILE="$RP/state.json" CO_AWAKE_EXIT_AFTER=3 $BIN --no-update-check --preset no-such-preset 2>&1 >/dev/null); rc=$?
sk "cold-start unknown keyword falls back to the default preset, persisted" \
   "$([ "$rc" = 0 ] && echo "$err" | grep -q 'not a known preset' && [ "$(preset)" = horse-white ] && echo 1 || echo 0)" \
   "rc=$rc persisted=$(preset) err=$err"
rm -rf "$RP"; mkdir -p "$RP"
CO_AWAKE_STATE_FILE="$RP/state.json" CO_AWAKE_EXIT_AFTER=5 $BIN --no-update-check --preset horse-black >/dev/null 2>&1 & app=$!
sleep 2
err=$(CO_AWAKE_STATE_FILE="$RP/state.json" $BIN --preset no-such-preset 2>&1 >/dev/null); rc=$?
alive=$(kill -0 $app 2>/dev/null && echo 1 || echo 0)
spool=$(ls -A "$RP/intents" 2>/dev/null)
wait $app; exit_rc=$?
sk "forwarding an unknown keyword exits 1 and leaves the instance's preset alone" \
   "$([ "$rc" = 1 ] && [ "$alive" = 1 ] && [ "$exit_rc" = 0 ] && echo "$err" | grep -q 'presets' && [ -z "$spool" ] && [ "$(preset)" = horse-black ] && echo 1 || echo 0)" \
   "rc=$rc alive=$alive exit_rc=$exit_rc spool=$spool persisted=$(preset) err=$err"
rm -rf "$RP"
echo "  unknown preset: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# A paused timed window keeps running out.
section "§3m expired-while-paused window [gui — needs WindowServer]"
pass=0; fail=0
MS="$PWD/tmp/qa-expired-paused"; rm -rf "$MS"; mkdir -p "$MS"
msset(){ plutil -extract "$1" raw -o - "$MS/state.json" 2>/dev/null; }
# 15% on battery is under the default 20% band, so the CLI arm is paused from the start.
CO_AWAKE_STATE_FILE="$MS/state.json" CO_AWAKE_FORCE_BATTERY=15:battery CO_AWAKE_EXIT_AFTER=15 \
  $BIN --no-update-check --keep-awake 3s >/dev/null 2>&1 & app=$!
sleep 5
before=$(msset keepAwake.enabled)
CO_AWAKE_STATE_FILE="$MS/state.json" $BIN --battery-threshold 10 >/dev/null 2>&1; rc=$?
after=""
for _ in 1 2 3 4 5 6 7 8 9 10; do after=$(msset keepAwake.enabled); [ "$after" = false ] && break; sleep 0.5; done
sk "past the deadline while paused the intent stays on; clearing the pause ends it, instance alive" \
   "$([ "$before" = true ] && [ "$rc" = 0 ] && [ "$after" = false ] && kill -0 $app 2>/dev/null && echo 1 || echo 0)" \
   "before=$before rc=$rc after=$after"
kill $app 2>/dev/null; wait $app 2>/dev/null
rm -rf "$MS"
echo "  expired-while-paused: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))

# --- §4 Error paths [gui] --------------------------------------------------
section "§4 error paths (fast, no modal) [gui — needs WindowServer]"
err=$(CO_AWAKE_STATE_FILE="$PWD/tmp/qa-lifecycle-state.json" \
      CO_AWAKE_EXIT_AFTER=1 $BIN --preset /no/such/file.gif 2>&1 >/dev/null); rc=$?
{ [ "$rc" = 0 ] && echo "$err" | grep -q "GIF file not found"; } && echo "  PASS bad GIF" || { echo "  FAIL bad GIF (rc=$rc)"; total_fail=$((total_fail+1)); }
mv gifs/presets.json gifs/presets.json.bak
err=$(CO_AWAKE_STATE_FILE="$PWD/tmp/qa-lifecycle-state.json" \
      CO_AWAKE_EXIT_AFTER=1 $BIN 2>&1 >/dev/null); rc=$?
mv gifs/presets.json.bak gifs/presets.json
{ [ "$rc" = 0 ] && echo "$err" | grep -q "Could not load preset manifest"; } && echo "  PASS missing manifest" || { echo "  FAIL missing manifest (rc=$rc)"; total_fail=$((total_fail+1)); }
[ -f gifs/presets.json ] && echo "  PASS manifest restored" || { echo "  FAIL manifest NOT restored"; total_fail=$((total_fail+1)); }
else
skip "§3 launch lifecycle + §4 error paths [gui]" "GUI tier not selected (--core); needs a WindowServer session"
fi

# What each reader actually PUTS ON THE BAR, read back off the live status item via LOG_SLOTS.
if [ "$RUN_GUI" = 1 ]; then
section "§5 reader readouts on the live item [gui — needs WindowServer]"
pass=0; fail=0
RO="$PWD/tmp/qa-readout-state.json"
rk(){ [ "$2" = 1 ] && { echo "  PASS [$1]"; pass=$((pass+1)); } || { echo "  FAIL [$1] $3"; fail=$((fail+1)); }; }
# `warming up` is legitimate for a counter-delta source on its first tick.
for spec in "cpu:CPU:%" "memory:MEM:%" "gpu:GPU:%" "network:NET:rate" "disk:DSK:rate" "battery:BAT:%" "temperature:TMP:deg" "bandwidth:BW:gbps"; do
  src=${spec%%:*}; rest=${spec#*:}; tag=${rest%%:*}; shape=${rest##*:}
  out=$(CO_AWAKE_LOG_SLOTS=1 CO_AWAKE_STATE_FILE="$RO" \
        CO_AWAKE_EXIT_AFTER=4.5 $BIN --display value --load-source "$src" 2>&1 | grep '^SLOTS')
  rm -f "$RO"
  # A source this machine lacks falls back to CPU and says so on stderr — not a failure (§3 covers it).
  if [ -z "$out" ] || ! echo "$out" | grep -q "label=\"$tag"; then
    echo "  NOTE [$src unavailable on this machine — reader disabled, launch fell back to cpu]"
    continue
  fi
  # Normalize U+2007 FIGURE SPACE to a plain space before matching.
  labels=$(echo "$out" | sed -E 's/.*label="([^"]*)".*/\1/' | sed $'s/\xe2\x80\x87/ /g' | grep -v '…' | sort -u)
  case "$shape" in
    %)    bad=$(echo "$labels" | grep -vE "^$tag +[0-9]{1,3}%$") ;;
    # The arrow/letter is followed by its own padding.
    rate) bad=$(echo "$labels" | grep -vE "^$tag +(↓|R) *[0-9.]+ +(↑|W) *[0-9.]+$") ;;
    # Degrees Celsius, a third shape — neither a percent nor a rate, so `%` above rejects it.
    deg)  bad=$(echo "$labels" | grep -vE "^$tag +[0-9]{1,3}°$") ;;
    # GB/s, one decimal, and the only label that spells its unit out.
    gbps) bad=$(echo "$labels" | grep -vE "^$tag +[0-9]+\.[0-9] GB/s$") ;;
  esac
  rk "$src readout has $tag's shape and an in-range value" \
     "$([ -z "$bad" ] && [ -n "$labels" ] && echo 1 || echo 0)" "unexpected: $(echo "$bad" | head -2)"
done
echo "  reader readouts: passes=$pass fails=$fail"; total_fail=$((total_fail+fail))
else
skip "§5 reader readouts [gui]" "GUI tier not selected (--core); needs a WindowServer session"
fi

# The launcher's guard matches the repo binary and an installed one alike (`/CoAwake( |$)`).
launcher_resident=""
[ "$RUN_LAUNCHER" = 1 ] && launcher_resident=$(pgrep -U "$(id -u)" -f "/CoAwake( |$)" | tr '\n' ' ')
if [ -n "$launcher_resident" ]; then
  section "§6 launcher wrapper + singleton [launcher]"
  echo "  NOTE [singleton=true (pid ${launcher_resident% }): §6 stops only what it started, so it ran nothing]"
elif [ "$RUN_LAUNCHER" = 1 ]; then
  section "§6 launcher wrapper + singleton [launcher]"
  # Cleanup signals only pids from `started` replies, each re-checked as /CoAwake first.
  started_pids=""
  # Its own state sandbox: the instances started here persist settings on exit.
  rm -rf tmp/qa-launcher-state; mkdir -p tmp/qa-launcher-state
  export CO_AWAKE_STATE_FILE="$PWD/tmp/qa-launcher-state/state.json"
  record_started(){
    last_started=$(printf '%s' "$1" | sed -n 's/.*"action":"started","pid":\([0-9][0-9]*\).*/\1/p')
    [ -n "$last_started" ] && started_pids="$started_pids $last_started"
  }
  CO_AWAKE_EXIT_AFTER=3 ./awake --foreground --load-source memory 2>&1 | tail -1

  # `build` is the in-app updater's build step: it must produce the binary and start NOTHING.
  touch CoAwake.swift
  ./awake build
  { [ CoAwake -nt CoAwake.swift ] \
    && ! pgrep -U "$(id -u)" -f "/CoAwake( |$)" >/dev/null; } \
    && echo "  PASS build builds and launches nothing" \
    || { echo "  FAIL build (binary stale, or it started an instance; /CoAwake now: $(pgrep -U "$(id -u)" -f "/CoAwake( |$)" | tr '\n' ' '))"
         # Reported, never signalled: a pid found by name is not one this section started.
         total_fail=$((total_fail+1)); }

  # Launch the "victim" instance with a generous self-exit window.
  out=$(CO_AWAKE_EXIT_AFTER=90 ./awake --load-source memory 2>/dev/null)
  record_started "$out"; victim=$last_started
  case "$out" in
    *"\"log\":\"$QA_DEFAULT_LOG\""*) echo "  PASS detached launch logs to CO_AWAKE_LOG_FILE" ;;
    *) echo "  FAIL detached launch log path (want $QA_DEFAULT_LOG, got: $out)"; total_fail=$((total_fail+1)) ;;
  esac
  [ -n "$victim" ] || { echo "  FAIL victim launch (want a started reply, got: $out)"; total_fail=$((total_fail+1)); }
  sleep 2

  # The guard runs BEFORE the compile, so a second `start` costs a pgrep and leaves the binary alone.
  touch CoAwake.swift
  before=$(stat -f %m CoAwake)
  # Capture into a var, then match without a pipe.
  out=$(./awake --load-source cpu 2>&1)
  # If the victim is gone this launches a fresh, unbounded instance: record it so cleanup stops it.
  record_started "$out"
  case "$out" in
    *"\"action\":\"forwarded\",\"pid\":$victim}"*) echo "  PASS second start forwards to the running instance" ;;
    *) echo "  FAIL second start (want forwarded to $victim, got: $out)"; total_fail=$((total_fail+1)) ;;
  esac
  [ "$(stat -f %m CoAwake)" = "$before" ] \
    && echo "  PASS forwarding start did not compile" \
    || { echo "  FAIL forwarding start rebuilt the binary (guard runs after the compile)"; total_fail=$((total_fail+1)); }
  # Bounded: a broken refusal would otherwise run a foreground app with no exit window and hang the gate.
  out=$(CO_AWAKE_EXIT_AFTER=5 ./awake --foreground 2>&1); rc=$?
  [ "$rc" = 1 ] \
    && echo "  PASS --foreground refused while an instance runs" \
    || { echo "  FAIL --foreground beside a live instance (rc=$rc, got: $out)"; total_fail=$((total_fail+1)); }

  # `snapshot` on the launcher: it goes to the binary ahead of BOTH the singleton guard and the compile.
  before=$(stat -f %m CoAwake)
  snap=$(./awake snapshot 2>&1); rc=$?
  { [ "$rc" = 0 ] && [ "$(printf '%s' "$snap" | grep -c '"v":')" = 1 ]; } \
    && echo "  PASS snapshot answers beside a live instance" \
    || { echo "  FAIL snapshot beside a live instance (rc=$rc, got: $snap)"; total_fail=$((total_fail+1)); }
  [ "$(stat -f %m CoAwake)" = "$before" ] \
    && echo "  PASS snapshot compiled nothing" \
    || { echo "  FAIL snapshot rebuilt the binary (dispatch runs after the compile)"; total_fail=$((total_fail+1)); }

  # No binary yet: a snapshot cannot compile one for itself (see above).
  mv CoAwake tmp/qa-once-binary-aside
  out=$(./awake snapshot 2>&1); rc=$?
  mv tmp/qa-once-binary-aside CoAwake
  case "$rc:$out" in
    2:*build*) echo "  PASS snapshot with no binary exits 2 and names build" ;;
    *) echo "  FAIL snapshot with no binary (rc=$rc, got: $out)"; total_fail=$((total_fail+1)) ;;
  esac

  # and the rebuild that the updater performs while an instance is live must not disturb it.
  ./awake build
  { [ -n "$victim" ] && kill -0 "$victim" 2>/dev/null; } \
    && echo "  PASS live instance survives a rebuild (pid $victim)" \
    || { echo "  FAIL live instance died during build (pid ${victim:-none})"; total_fail=$((total_fail+1)); }

  for p in $started_pids; do
    ps -p "$p" -o command= 2>/dev/null | grep -Eq '/CoAwake( |$)' || continue
    kill "$p" 2>/dev/null
    for _ in $(seq 10); do kill -0 "$p" 2>/dev/null || break; sleep 0.5; done
    # A survivor is a leaked test instance, never a silent pass.
    kill -0 "$p" 2>/dev/null \
      && { echo "  FAIL cleanup: started pid $p still alive 5s after SIGTERM"; total_fail=$((total_fail+1)); }
  done
  export CO_AWAKE_STATE_FILE="$QA_DEFAULT_STATE" CO_AWAKE_LOG_FILE="$QA_DEFAULT_LOG"
else
  skip "§6 launcher wrapper [launcher]" "opt-in — re-run with: tests/qa.sh --all"
fi

# --- Cleanup + verdict -----------------------------------------------------
rm -f "$BIN" ./tmp/qa-lifecycle-state.json ./tmp/qa-ka-state.json ./tmp/qa-settings-state.json
printf '\n'
host_state_after=$(record_host_state)
if [ "$host_state_before" != "$host_state_after" ]; then
  # A change is a FAIL either way, but not necessarily QA's.
  echo "  FAIL Q2 host-state sentinel: host state changed during QA"
  diff <(echo "$host_state_before") <(echo "$host_state_after") | sed -n 's/^</    before:/p; s/^>/    after: /p'
  resident=$(pgrep -U "$(id -u)" -f 'CoAwake' | tr '\n' ' ')
  if [ -n "$resident" ]; then
    echo "    a CoAwake instance is resident now (pid $resident) — likely its own write; re-run with it stopped to rule QA in or out"
  else
    echo "    no CoAwake instance resident now — if none ran during QA, a test escaped its CO_AWAKE_STATE_FILE or CO_AWAKE_LOG_FILE sandbox"
  fi
  total_fail=$((total_fail+1))
else
  echo "  PASS Q2 host-state sentinel: real state directory and detached-launch log untouched"
fi

if [ "$total_fail" = 0 ]; then echo "QA: ALL PASS"; exit 0
else echo "QA: $total_fail FAILING section(s)"; exit 1; fi
