#!/bin/bash
# Remove the co-awake login item — the exact inverse of install-login-item.sh:
# deregister the LaunchAgent, then delete its plist and log. No root, no residue
# (no receipts DB, no Background Task Management entry). Safe to run repeatedly.
set -euo pipefail

for entry in $(env | grep -E "^CO_AWARENESS_[^=]+=" || true); do
  var="${entry%%=*}"
  val="${entry#*=}"
  if [ -n "$val" ]; then
    echo "error: $var is retired; see --help for current CO_AWAKE_* environment variables." >&2
    exit 1
  fi
done

LABEL="com.binle.coawake"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/co-awake.log"
DOMAIN="gui/$(id -u)"

# bootout reverses bootstrap: stops the supervised process and removes the registration.
# (We never use `launchctl disable`, which would leave a persistent override behind.)
# Its status is not the test (it fails harmlessly when nothing is registered); launchd's answer is.
# The plist is deleted only once launchd confirms the job is gone, so a failed removal is reported
# and leaves a state the next run can retry, rather than a deleted plist beside a live job.
# `launchctl print` exits 0 for a registered job and 113 for none; any other code is launchctl itself
# failing, which must never read as "deregistered" (that would delete the plist beside a live job).
registered() {
  local rc=0
  launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) return 0 ;;
    112|113) return 1 ;;  # 113: no such job; 112: no GUI domain for this user, so no job either
    *) echo "error: launchctl print $DOMAIN/$LABEL failed (exit $rc); left $PLIST in place" >&2; exit 1 ;;
  esac
}

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
for _ in $(seq 1 100); do
  registered || break
  sleep 0.1
done
if registered; then
  echo "error: $LABEL is still registered after bootout; left $PLIST in place. Retry, or check: launchctl print $DOMAIN/$LABEL" >&2
  exit 1
fi
rm -f "$PLIST"
rm -f "$LOG" "/tmp/$LABEL.log" "/tmp/co-awake.log"

echo "Removed login item: $LABEL"
echo "  deregistered; plist + log deleted; nothing else was installed."
echo "Note: an instance you launched manually is not affected — stop it with: pkill -f 'CoAwake'"
