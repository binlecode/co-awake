#!/bin/bash
# Install/uninstall smoke test — exercises install.sh and uninstall.sh end-to-end inside a throwaway
# sandbox under tmp/, cloning from the LOCAL repo (committed HEAD). It never touches your real
# ~/.local, ~/Library/LaunchAgents, or any running instance: the LaunchAgent-removal and pkill steps
# in uninstall.sh are neutralized in the sandbox copy (they act on global state, not the sandbox).
# Run from the repo root:  tests/install-smoke.sh   (exits 0 on success)
set -uo pipefail
cd "$(dirname "$0")/.."

ROOT="$PWD/tmp/install-smoke"
REPO_URL="file://$PWD"
fail=0
say(){ printf '\n=== %s ===\n' "$1"; }
chk(){ [ "$1" = "$2" ] && echo "  PASS $3" || { echo "  FAIL $3 (got '$1' want '$2')"; fail=$((fail+1)); }; }

# Backstop: nothing this test starts may outlive it. The sandbox gets deleted, so a survivor loses
# gifs/presets.json underneath itself and throws a modal startup error at the developer — which a
# failing test must not do on top of failing. `-f "$ROOT"` scopes every signal to this sandbox's own
# processes, so it can never reach the real instance (the same rule the neutralized pkill below
# follows). On EXIT, so an early failure can't skip it.
trap 'pkill -U "$(id -u)" -f "$ROOT" 2>/dev/null' EXIT

rm -rf "$ROOT"

say "fresh install into sandbox"
CO_AWAKE_HOME="$ROOT/share/co-awake" BIN_DIR="$ROOT/bin" \
  CO_AWAKE_REPO_URL="$REPO_URL" bash install.sh >/dev/null 2>&1
chk "$([ -L "$ROOT/bin/awake" ] && echo y)" y "launcher symlink created"
chk "$([ -x "$ROOT/share/co-awake/CoAwake" ] && echo y)" y "binary built"
# Installing BUILDS; it must never START the app — the only launch install.sh offers is the opt-in
# login item, and this run answers no to that prompt. Worth asserting because "binary built" alone
# can't tell a precompile from a full launch that happened to leave a binary behind: seen for real
# when install.sh's build step began calling a launcher flag that the cloned (committed) launcher
# didn't have yet, so it was forwarded as an app argument and started an instance out of the sandbox.
#
# Then KILL what it found, which is not optional tidiness. The uninstall step below deletes the
# sandbox, and a surviving instance loses gifs/presets.json out from under itself and throws a modal
# startup error at whoever is sitting there — a test that fails should not also leave a dialog on the
# developer's screen. Every pattern here is scoped to $ROOT, so it can only match this sandbox's own
# processes, never the developer's live instance.
sleep 1
chk "$(pgrep -U "$(id -u)" -f "$ROOT" >/dev/null && echo y || echo n)" n "install started no instance"
pkill -U "$(id -u)" -f "$ROOT" 2>/dev/null && echo "  (killed the sandbox instance it started)"

say "re-run install (update path, not clone)"
out=$(CO_AWAKE_HOME="$ROOT/share/co-awake" BIN_DIR="$ROOT/bin" \
  CO_AWAKE_REPO_URL="$REPO_URL" bash install.sh 2>&1)
echo "$out" | grep -q "Updating existing install" && echo "  PASS took update path" || { echo "  FAIL did not update in place"; fail=$((fail+1)); }

say "installed launcher runs"
"$ROOT/share/co-awake/awake" --help >/dev/null 2>&1
chk "$?" 0 "launcher --help rc=0"

# Sandbox uninstall: neutralize the two global-state steps (real plist + real pkill) so the smoke
# test only exercises the sandbox-scoped symlink + dir removal.
say "uninstall (sandboxed: global steps neutralized)"
# The pkill neutralizer matches the whole `if pkill …` line, not a `pkill -f` substring: the real
# line carries a `-U "$(id -u)"` scope flag, and a substring pattern would silently stop matching
# the next time its flags change — letting the smoke test kill the developer's live instance.
# LABEL too: uninstall.sh also acts on a job launchd still holds under that label, and the sandbox must
# never reach the developer's real login item.
sed -e 's#^LABEL=.*#LABEL="com.binle.coawake.install-smoke-nonexistent"#' \
    -e 's#^PLIST=.*#PLIST="$INSTALL_DIR/nonexistent.plist"#' -e 's#^if pkill .*#if true; then#' \
  uninstall.sh > "$ROOT/uninstall-sandbox.sh"
CO_AWAKE_HOME="$ROOT/share/co-awake" BIN_DIR="$ROOT/bin" \
  bash "$ROOT/uninstall-sandbox.sh" --yes >/dev/null 2>&1
chk "$([ -L "$ROOT/bin/awake" ] && echo present || echo gone)" gone "symlink removed"
chk "$([ -d "$ROOT/share/co-awake" ] && echo present || echo gone)" gone "install dir removed"

say "uninstall refuses a non-checkout dir"
mkdir -p "$ROOT/share/co-awake"; echo x > "$ROOT/share/co-awake/not-a-repo.txt"
CO_AWAKE_HOME="$ROOT/share/co-awake" BIN_DIR="$ROOT/bin" \
  bash "$ROOT/uninstall-sandbox.sh" --yes >/dev/null 2>&1
chk "$([ -d "$ROOT/share/co-awake" ] && echo present || echo gone)" present "left non-checkout dir intact"

say "a failed build stops the install"
# A sandbox clone of committed HEAD with CoAwake.swift broken by one extra commit: install.sh must exit
# non-zero and must not link the launcher onto PATH or report "Installed.".
BROKEN="$ROOT/broken-src"
git clone --quiet "$REPO_URL" "$BROKEN"
printf '\nthis is not swift\n' >> "$BROKEN/CoAwake.swift"
git -C "$BROKEN" -c user.name=smoke -c user.email=smoke@invalid commit --quiet -am "break build"
rc=0; out=$(CO_AWAKE_HOME="$ROOT/broken-share/co-awake" BIN_DIR="$ROOT/broken-bin" \
  CO_AWAKE_REPO_URL="file://$BROKEN" bash install.sh 2>&1) || rc=$?
chk "$rc" 1 "install.sh exits 1 on a failed build"
chk "$([ -e "$ROOT/broken-bin/awake" ] && echo present || echo absent)" absent "no launcher link after a failed build"
chk "$(grep -q 'Installed\.' <<<"$out" && echo y || echo n)" n "no 'Installed.' after a failed build"

say "--login keeps the args baked into an existing login item"
# Isolation: a sandbox copy of install.sh reads a fixture plist under $ROOT and prints the argv it would
# hand to install-login-item.sh instead of running it, so no real LaunchAgent is written or registered.
# The copy is checked before use: if the substitution did not take, these cases are skipped as FAIL.
LOGIN_SH="$ROOT/install-login-sandbox.sh"
cat > "$ROOT/login.sed" <<EOF
s#^PLIST=.*#PLIST="$ROOT/login.plist"#
s#^\( *\)"\\\$INSTALL_DIR/scripts/install-login-item.sh"#\1printf 'ARGV:[%s]\\\\n'#
EOF
sed -f "$ROOT/login.sed" install.sh > "$LOGIN_SH"
# shellcheck disable=SC2016  # the pattern matches a literal $INSTALL_DIR in install.sh
if grep -q '^ *"\$INSTALL_DIR/scripts/install-login-item.sh"' "$LOGIN_SH" || ! grep -q 'ARGV:' "$LOGIN_SH"; then
  echo "  FAIL sandbox copy would still call install-login-item.sh; --login cases skipped"; fail=$((fail+1))
else
  plist(){ { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>ProgramArguments</key><array>\n'
             printf '%s\n' "$@"; printf '</array></dict></plist>\n'; } > "$ROOT/login.plist"; }
  login(){ CO_AWAKE_HOME="$ROOT/login-share/co-awake" BIN_DIR="$ROOT/login-bin" \
             CO_AWAKE_REPO_URL="$REPO_URL" bash "$LOGIN_SH" --login </dev/null 2>&1; }
  argv(){ grep '^ARGV:' <<<"$1" | tr '\n' ' '; }

  plist '<string>/x/CoAwake</string>' '<string>start</string>' '<string>--preset</string>' \
        '<string>a b &amp; c</string>' '<string>--keep-awake</string>' '<string>on</string>'
  rc=0; out=$(login) || rc=$?
  chk "$rc" 0 "--login with baked args rc=0"
  chk "$(argv "$out")" "ARGV:[--preset] ARGV:[a b & c] ARGV:[--keep-awake] ARGV:[on] " "baked args handed back verbatim"

  rm -f "$ROOT/login.plist"
  rc=0; out=$(login) || rc=$?
  chk "$rc" 0 "--login without a plist rc=0"
  chk "$(argv "$out")" "ARGV:[] " "no plist: no args"

  plist '<string>/x/CoAwake</string>' '<string>start</string>' '<dict><key>k</key><string>v</string></dict>'
  rc=0; out=$(login) || rc=$?
  chk "$rc" 1 "--login refuses a non-string entry"
  chk "$(argv "$out")" "" "non-string entry: install-login-item.sh not reached"
fi

say "a run without --login points a running login item at kickstart"
# Stand-in for the login item: LABEL in a sandbox copy is swapped for a gui-domain job that is running
# right now. The hint is only printed, never executed, so the stand-in job is not touched.
svc=$(launchctl list 2>/dev/null | awk '$1 ~ /^[0-9]+$/ && $3 ~ /^com\.apple\./ {print $3; exit}')
job=""; [ -n "$svc" ] && job="$(launchctl print "gui/$(id -u)/$svc" 2>/dev/null || true)"
case "$job" in
  *"state = running"*)
    hint(){ sed -e "s#^LABEL=.*#LABEL=\"$1\"#" install.sh > "$ROOT/install-hint-sandbox.sh"
            CO_AWAKE_HOME="$ROOT/login-share/co-awake" BIN_DIR="$ROOT/login-bin" \
              CO_AWAKE_REPO_URL="$REPO_URL" bash "$ROOT/install-hint-sandbox.sh" </dev/null 2>&1; }
    out=$(hint "$svc")
    chk "$(grep -cF "kickstart -k \"gui/\$(id -u)/$svc\"" <<<"$out")" 1 "kickstart hint names the running job"
    out=$(hint "com.binle.coawake.install-smoke-nonexistent")
    chk "$(grep -c 'kickstart' <<<"$out")" 0 "no hint without a registered job"
    ;;
  *) echo "  NOTE no running gui-domain job to stand in for the login item; hint not checked" ;;
esac

say "refusal of retired CO_AWARENESS_HOME"
rc=0; CO_AWARENESS_HOME="$ROOT/share/co-awake" bash install.sh >/dev/null 2>&1 || rc=$?
chk "$rc" 1 "install.sh refuses CO_AWARENESS_HOME"
rc=0; CO_AWARENESS_HOME="$ROOT/share/co-awake" bash uninstall.sh --yes >/dev/null 2>&1 || rc=$?
chk "$rc" 1 "uninstall.sh refuses CO_AWARENESS_HOME"

rm -rf "$ROOT"
printf '\n'
[ "$fail" = 0 ] && { echo "install-smoke: ALL PASS"; exit 0; } || { echo "install-smoke: $fail FAIL"; exit 1; }
