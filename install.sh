#!/bin/bash
# co-awake — one-line installer.
#
#   curl -fsSL https://raw.githubusercontent.com/binlecode/co-awake/main/install.sh | bash
#
# This app is source-based: the launcher compiles CoAwake.swift on demand and reads
# gifs/ + presets.json relative to the source, so the whole repo lives at a permanent path. This
# script clones (or updates) it into ~/.local/share/co-awake, precompiles the binary,
# symlinks the launcher onto your PATH at $BIN_DIR/awake (default ~/.local/bin/awake), then
# optionally sets up start-at-login via the per-user LaunchAgent.
#
# Re-running it is the update path: it fast-forwards the checkout, rebuilds, keeps the arguments
# already baked into an existing login item when --login reloads it, and tells you to restart a
# login item it did not reload. Pass the same BIN_DIR on every install, update and uninstall:
# each run only manages the link in its own BIN_DIR.
#
# Env overrides: CO_AWAKE_HOME (install dir), BIN_DIR (symlink dir),
#                CO_AWAKE_REPO_URL (clone source).
# Flags: --login (set up start-at-login without prompting), -h/--help.
#
# The whole body runs from main() invoked on the LAST line, so a truncated `curl | bash` download
# (network drop mid-stream) can't execute a partial install — bash won't call an undefined/partial
# main. Keep `main "$@"` as the final statement.
set -euo pipefail

REPO="binlecode/co-awake"
REPO_URL="${CO_AWAKE_REPO_URL:-https://github.com/$REPO.git}"
INSTALL_DIR="${CO_AWAKE_HOME:-$HOME/.local/share/co-awake}"
# Default pairs with the ~/.local/share install dir (XDG user layout), is always user-writable
# (no sudo, unlike /usr/local/bin), and is the common choice for curl|bash installers. A setup
# with its own convention (e.g. ~/bin) overrides it with BIN_DIR on every run.
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
LAUNCHER_NAME="awake"
LABEL="com.binle.coawake"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m ✓ \033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m ! \033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
co-awake installer

Usage: install.sh [--login]
  --login      set up start-at-login without prompting (default: ask if interactive)
  -h, --help   show this help

Installs to \$CO_AWAKE_HOME (default ~/.local/share/co-awake) and
symlinks the launcher into \$BIN_DIR (default ~/.local/bin).
EOF
  exit 0
}

main() {
  for entry in $(env | grep -E "^CO_AWARENESS_[^=]+=" || true); do
    var="${entry%%=*}"
    val="${entry#*=}"
    if [ -n "$val" ]; then
      die "$var is retired; see --help for current CO_AWAKE_* environment variables."
    fi
  done
  local DO_LOGIN="prompt"   # prompt | yes

  while [ $# -gt 0 ]; do
    case "$1" in
      --login)   DO_LOGIN="yes" ;;
      -h|--help) usage ;;
      *)         die "unknown argument: $1 (see --help)" ;;
    esac
    shift
  done

  # --- Preflight -------------------------------------------------------------
  info "co-awake installer"

  [ "$(uname -s)" = "Darwin" ] || die "this is a macOS-only menu bar app (found $(uname -s))"

  if ! command -v git >/dev/null 2>&1 || ! command -v swiftc >/dev/null 2>&1; then
    warn "git and swiftc are required (both ship with the Xcode Command Line Tools)."
    die "install them with:  xcode-select --install"
  fi
  ok "macOS $(sw_vers -productVersion 2>/dev/null || true), $(swiftc --version 2>/dev/null | head -1)"

  # --- Fetch / update --------------------------------------------------------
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

  # --- Build -----------------------------------------------------------------
  # Through the launcher's `build`, never a swiftc line of our own: the launcher is the single
  # place the build command lives, so an installed binary can't end up built with different flags
  # than a later rebuild would use. This pairs THIS script with the launcher it just cloned/pulled,
  # which is sound because both come from the same commit — but it means a change to the command isn't
  # exercised by tests/install-smoke.sh until it is committed (that test clones committed HEAD).
  info "Compiling (swiftc -O)…"
  # A failed build stops the install: reporting "Installed." over a binary that does not build would
  # only move the failure to the first launch or the login item, where nobody is watching.
  "$INSTALL_DIR/$LAUNCHER_NAME" build || die "build failed in $INSTALL_DIR; fix the error above and re-run"
  ok "Built $INSTALL_DIR/CoAwake"

  # --- Link onto PATH --------------------------------------------------------
  mkdir -p "$BIN_DIR"
  ln -sf "$INSTALL_DIR/$LAUNCHER_NAME" "$BIN_DIR/$LAUNCHER_NAME"
  ok "Linked $BIN_DIR/$LAUNCHER_NAME -> $INSTALL_DIR/$LAUNCHER_NAME"

  # --- Start at login (optional) ---------------------------------------------
  # Prompt only when a terminal is actually openable; a piped `curl | bash` in a headless
  # context has no usable tty, so it safely skips (the `{ : < /dev/tty; }` tests openability,
  # not mere existence, and swallows the "Device not configured" error).
  if [ "$DO_LOGIN" = "prompt" ] && { : < /dev/tty; } 2>/dev/null; then
    printf '\n'
    read -r -p "Start co-awake now and at every login? [y/N] " reply < /dev/tty || reply=""
    case "$reply" in [Yy]*) DO_LOGIN="yes" ;; esac
  fi
  if [ "$DO_LOGIN" = "yes" ]; then
    # Keep the arguments baked into an existing login item (--preset, --load-source, --keep-awake…):
    # install-login-item.sh writes exactly the argv it is given, so calling it bare would silently
    # reset them to defaults. ProgramArguments is "<binary> start <args…>" of strings only; a plist in
    # any other shape stops the install instead of being guessed at. Every entry is type-checked first
    # (`plutil -extract … raw` would flatten a non-string into a plausible-looking string), and the
    # loop ends only on plutil's "no value at that key path"; any other read failure stops the install.
    local baked=() i val kind
    if [ -f "$PLIST" ]; then
      local fix="re-create it with $INSTALL_DIR/scripts/install-login-item.sh, or remove it, then re-run"
      [ "$(plutil -type ProgramArguments "$PLIST" 2>/dev/null)" = "array" ] \
        || die "cannot read a ProgramArguments array from $PLIST; $fix"
      i=0
      while :; do
        if ! kind="$(plutil -type "ProgramArguments.$i" "$PLIST" 2>&1)"; then
          case "$kind" in *"No value at that key path"*) break ;; esac
          die "cannot read ProgramArguments.$i from $PLIST ($kind); $fix"
        fi
        [ "$kind" = "string" ] || die "ProgramArguments.$i in $PLIST is a $kind, not a string; $fix"
        val="$(plutil -extract "ProgramArguments.$i" raw -o - "$PLIST")" \
          || die "cannot read ProgramArguments.$i from $PLIST; $fix"
        case "$i" in
          0) ;;
          1) [ "$val" = "start" ] || die "ProgramArguments.1 in $PLIST is '$val', not 'start'; $fix" ;;
          *) baked+=("$val") ;;
        esac
        i=$((i + 1))
      done
      [ "$i" -ge 2 ] || die "ProgramArguments in $PLIST has $i entries, not '<binary> start …'; $fix"
    fi
    info "Setting up start-at-login LaunchAgent…"
    "$INSTALL_DIR/scripts/install-login-item.sh" ${baked[@]+"${baked[@]}"}
  else
    info "Skipping start-at-login (enable later: $INSTALL_DIR/scripts/install-login-item.sh)"
    # A running login item keeps the binary it started with; this run did not reload it. Registered but
    # not running (Exit from the menu) needs nothing: its next start picks up the new build.
    local job
    job="$(launchctl print "gui/$(id -u)/$LABEL" 2>/dev/null || true)"
    case "$job" in
      *"state = running"*)
        warn "The running login item still uses the previous build. Restart it when convenient:"
        # shellcheck disable=SC2016  # $(id -u) is intentionally literal — the user pastes this command
        printf '    launchctl kickstart -k "gui/$(id -u)/%s"\n' "$LABEL"
        warn "(a restart re-applies the args baked into the login item, including --keep-awake; a Keep Awake armed from the menu or bound to a process is dropped — re-arm it afterwards)"
        ;;
    esac
  fi

  # --- Done ------------------------------------------------------------------
  printf '\n'
  ok "Installed."
  case ":$PATH:" in
    *":$BIN_DIR:"*) info "Run it:  $LAUNCHER_NAME" ;;
    *)
      warn "$BIN_DIR is not on your PATH. Add it, then reopen your shell:"
      # shellcheck disable=SC2016  # $PATH is intentionally literal — it goes into the user's .zshrc
      printf '    echo '\''export PATH="%s:$PATH"'\'' >> ~/.zshrc\n' "$BIN_DIR"
      info "Or run it directly:  $INSTALL_DIR/$LAUNCHER_NAME"
      ;;
  esac
}

main "$@"
