#!/bin/bash
# co-awake — one-line installer.
#
#   curl -fsSL https://raw.githubusercontent.com/binlecode/co-awake/main/install.sh | bash
#
# This app is source-based: the launcher compiles CoAwake.swift on demand and reads
# gifs/ + presets.json relative to the source, so the whole repo lives at a permanent path. This
# script clones (or updates) it into ~/.local/share/co-awake, builds the binary and symlinks the
# launcher onto your PATH at $BIN_DIR/awake (default ~/.local/bin/awake).
#
# Re-running it is the update path: it fast-forwards the checkout and rebuilds; a failed build stops it.
# --login also (re)registers the login item. Pass the same BIN_DIR on every install, update and
# uninstall: each run only manages the link in its own BIN_DIR.
#
# Env overrides: CO_AWAKE_HOME (install dir), BIN_DIR (symlink dir), CO_AWAKE_REPO_URL (clone source).
#
# The whole body runs from main() invoked on the LAST line, so a truncated `curl | bash` download
# can't execute a partial install. Keep `main "$@"` as the final statement.
set -euo pipefail

REPO="binlecode/co-awake"
REPO_URL="${CO_AWAKE_REPO_URL:-https://github.com/$REPO.git}"
INSTALL_DIR="${CO_AWAKE_HOME:-$HOME/.local/share/co-awake}"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
LAUNCHER_NAME="awake"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m ✓ \033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m ! \033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
co-awake installer

Usage: install.sh [--login]
  --login      also start co-awake now and at every login
  -h, --help   show this help

Installs to \$CO_AWAKE_HOME (default ~/.local/share/co-awake) and
symlinks the launcher into \$BIN_DIR (default ~/.local/bin).
EOF
  exit 0
}

main() {
  local do_login="no"
  while [ $# -gt 0 ]; do
    case "$1" in
      --login)   do_login="yes" ;;
      -h|--help) usage ;;
      *)         die "unknown argument: $1 (see --help)" ;;
    esac
    shift
  done

  info "co-awake installer"
  [ "$(uname -s)" = "Darwin" ] || die "this is a macOS-only menu bar app (found $(uname -s))"
  if ! command -v git >/dev/null 2>&1 || ! command -v swiftc >/dev/null 2>&1; then
    die "git and swiftc are required; install them with:  xcode-select --install"
  fi

  if [ -d "$INSTALL_DIR/.git" ]; then
    info "Updating existing install at $INSTALL_DIR"
    git -C "$INSTALL_DIR" pull --quiet --ff-only
  else
    [ -e "$INSTALL_DIR" ] && die "$INSTALL_DIR exists but is not a git checkout; move it aside and retry"
    info "Cloning $REPO_URL"
    mkdir -p "$(dirname "$INSTALL_DIR")"
    git clone --quiet "$REPO_URL" "$INSTALL_DIR"
  fi
  ok "Source at $INSTALL_DIR ($(git -C "$INSTALL_DIR" describe --tags --always 2>/dev/null || echo unknown))"

  # Through the launcher's `build`, the one place the build command lives.
  "$INSTALL_DIR/$LAUNCHER_NAME" build || die "build failed in $INSTALL_DIR; fix the error above and re-run"
  ok "Built $INSTALL_DIR/build/CoAwake"

  mkdir -p "$BIN_DIR"
  ln -sf "$INSTALL_DIR/$LAUNCHER_NAME" "$BIN_DIR/$LAUNCHER_NAME"
  ok "Linked $BIN_DIR/$LAUNCHER_NAME -> $INSTALL_DIR/$LAUNCHER_NAME"

  if [ "$do_login" = "yes" ]; then
    "$INSTALL_DIR/scripts/install-login-item.sh"
  fi

  ok "Installed."
  case ":$PATH:" in
    *":$BIN_DIR:"*) info "Run it:  $LAUNCHER_NAME" ;;
    *) warn "$BIN_DIR is not on your PATH; add it, or run $INSTALL_DIR/$LAUNCHER_NAME" ;;
  esac
}

main "$@"
