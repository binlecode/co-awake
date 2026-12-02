#!/bin/bash
# co-awake — uninstaller. Reverses install.sh.
#
#   ~/.local/share/co-awake/uninstall.sh
#
# Removes, in order: the start-at-login LaunchAgent (if enabled), any running instance, the
# launcher symlink on your PATH, and the cloned install directory. It only removes things it
# recognizes as ours (a symlink pointing into the install dir; a dir that is our git checkout),
# so it won't clobber an unrelated file of the same name.
#
# Env overrides (match install.sh): CO_AWAKE_HOME (install dir), BIN_DIR (symlink dir).
# Flags: --yes (don't prompt before deleting the install dir), -h/--help.
set -euo pipefail

for entry in $(env | grep -E "^CO_AWARENESS_[^=]+=" || true); do
  var="${entry%%=*}"
  val="${entry#*=}"
  if [ -n "$val" ]; then
    printf "\033[1;31merror:\033[0m %s is retired; see --help for current CO_AWAKE_* environment variables.\n" "$var" >&2
    exit 1
  fi
done

INSTALL_DIR="${CO_AWAKE_HOME:-$HOME/.local/share/co-awake}"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
LAUNCHER_NAME="awake"
LABEL="com.binle.coawake"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

ASSUME_YES="no"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m ✓ \033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m ! \033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
co-awake uninstaller

Usage: uninstall.sh [--yes]
  --yes        remove the install dir without asking
  -h, --help   show this help

Removes the LaunchAgent (if any), the PATH symlink in \$BIN_DIR, and the install dir
(\$CO_AWAKE_HOME, default ~/.local/share/co-awake).
EOF
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    --yes)     ASSUME_YES="yes" ;;
    -h|--help) usage ;;
    *)         die "unknown argument: $1 (see --help)" ;;
  esac
  shift
done

info "co-awake uninstaller"

# --- 1. Start-at-login LaunchAgent ----------------------------------------
# One removal path: the login-item uninstaller. No inline copy of it here — a second copy drifts, and
# a failed removal stops the uninstall instead of carrying on to delete the checkout that holds it.
# A job launchd still holds counts even when its plist is already gone: the program it points at is
# about to be deleted. `launchctl print` exits 113 for no such job and 112 when this user has no GUI
# domain (an ssh session); any other failure stops here.
label_rc=0
launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || label_rc=$?
case "$label_rc" in
  0|112|113) ;;
  *) die "launchctl print gui/$(id -u)/$LABEL failed (exit $label_rc); nothing was removed" ;;
esac
if [ -e "$PLIST" ] || [ "$label_rc" = 0 ]; then
  info "Removing start-at-login LaunchAgent…"
  [ -x "$INSTALL_DIR/scripts/uninstall-login-item.sh" ] \
    || die "$PLIST exists but $INSTALL_DIR/scripts/uninstall-login-item.sh is missing; remove the login item by hand first"
  "$INSTALL_DIR/scripts/uninstall-login-item.sh" || die "login-item removal failed; nothing else was removed"
fi

# --- 2. Stop any running instance -----------------------------------------
# `-U "$(id -u)"` for the same reason as the launcher's singleton guard: unscoped, this
# targets every user's instances, so it would try (and under sudo, succeed) to kill an
# instance belonging to another logged-in account. Uninstalling is a per-user operation.
if pkill -U "$(id -u)" -f "/CoAwake( |$)" 2>/dev/null; then
  ok "Stopped running instance"
fi

# --- 3. PATH symlink -------------------------------------------------------
link="$BIN_DIR/$LAUNCHER_NAME"
if [ -L "$link" ]; then
  case "$(readlink "$link")" in
    "$INSTALL_DIR"/*) rm -f "$link"; ok "Removed symlink $link" ;;
    *) warn "Left $link (does not point into $INSTALL_DIR)" ;;
  esac
elif [ -e "$link" ]; then
  warn "Left $link (not a symlink — not created by the installer)"
fi

# --- 4. Install directory --------------------------------------------------
if [ -d "$INSTALL_DIR/.git" ]; then
  # Deleting is destructive, so default to KEEP unless consent is explicit: --yes, or an
  # interactive y/N answer. A non-interactive run without --yes (piped/automation, no tty) leaves
  # the dir in place rather than silently `rm -rf`-ing it — pass --yes to delete unattended.
  remove="no"
  if [ "$ASSUME_YES" = "yes" ]; then
    remove="yes"
  elif { : < /dev/tty; } 2>/dev/null; then
    read -r -p "Delete the install dir $INSTALL_DIR? [y/N] " reply < /dev/tty || reply=""
    case "$reply" in [Yy]*) remove="yes" ;; esac
  else
    warn "No terminal and --yes not given; leaving $INSTALL_DIR (re-run with --yes to delete)"
  fi
  if [ "$remove" = "yes" ]; then
    rm -rf "$INSTALL_DIR"
    ok "Removed $INSTALL_DIR"
  else
    info "Left $INSTALL_DIR in place"
  fi
elif [ -e "$INSTALL_DIR" ]; then
  warn "Left $INSTALL_DIR (not our git checkout — remove it manually if you're sure)"
else
  info "No install dir at $INSTALL_DIR"
fi

printf '\n'
ok "Uninstalled."
