#!/bin/bash
# Register co-awake as a per-user login item (one LaunchAgent plist; no root, no .app bundle).
# Takes no arguments: the job runs `build/CoAwake start`, and every setting comes from state.json.
# Re-running regenerates the plist and reloads the job. Reversed by scripts/uninstall-login-item.sh.
set -euo pipefail
[ $# -eq 0 ] || { echo "error: install-login-item.sh takes no arguments (settings persist in state.json)" >&2; exit 1; }

LABEL="com.binle.coawake"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/co-awake.log"
DOMAIN="gui/$(id -u)"
REPO_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LAUNCHER="$REPO_DIR/awake"
BINARY="$REPO_DIR/build/CoAwake"

# The launcher's `build` owns the compile, the ad-hoc signature and the atomic rename.
"$LAUNCHER" build
[ -x "$BINARY" ] || { echo "error: no binary at $BINARY" >&2; exit 1; }

xml_escape(){ local s="$1"; s="${s//&/&amp;}"; s="${s//</&lt;}"; s="${s//>/&gt;}"; printf '%s' "$s"; }
mkdir -p "$(dirname "$PLIST")" "$(dirname "$LOG")"
# launchd runs the signed Mach-O directly; CO_AWAKE_LAUNCHER lets the in-app updater call `awake build`.
# No KeepAlive: Exit from the menu quits until the next login.
printf '%s\n' "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>$(xml_escape "$BINARY")</string>
        <string>start</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin</string>
        <key>CO_AWAKE_BIN_NAME</key>
        <string>awake</string>
        <key>CO_AWAKE_LAUNCHER</key>
        <string>$(xml_escape "$LAUNCHER")</string>
        <key>CO_AWAKE_LAUNCH_MODE</key>
        <string>attached</string>
    </dict>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$(xml_escape "$LOG")</string>
    <key>StandardErrorPath</key>
    <string>$(xml_escape "$LOG")</string>
</dict>
</plist>" > "$PLIST"

# bootout is asynchronous: wait until the job and its old process are both gone, or bootstrap races the
# teardown and the new job refuses (already running, exit 1) beside the old binary. RunAtLoad starts the new job.
old_pid="$(launchctl print "$DOMAIN/$LABEL" 2>/dev/null | awk '/^[[:space:]]*pid = / { print $3; exit }' || true)"
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
gone() { ! launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1 && { [ -z "$old_pid" ] || ! kill -0 "$old_pid" 2>/dev/null; }; }
for _ in $(seq 1 100); do gone && break; sleep 0.1; done
gone || { echo "error: $LABEL (pid ${old_pid:-none}) still up after bootout; nothing bootstrapped, re-run" >&2; exit 1; }
# A failed bootstrap must not leave a RunAtLoad plist behind that starts the app at the next login.
launchctl bootstrap "$DOMAIN" "$PLIST" || { rm -f "$PLIST"; echo "error: launchctl bootstrap failed; plist removed" >&2; exit 1; }

echo "Installed login item $LABEL: $BINARY start (log: $LOG)"
