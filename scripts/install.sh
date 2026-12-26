#!/usr/bin/env bash
# Install, update, check or remove Silky Smooth Silicon.
set -eu

ROOT="$(CDPATH='' cd -P "$(dirname "$0")/.." && pwd)"
APP_NAME="Silky Smooth Silicon.app"
PREFIX="${HOME}/.local/bin"
APP_DIR=""
FROM=""
MODE="install"
COPY=0
DRY_RUN=0
LAUNCH=1
ASSUME_YES=0
ONE_CLICK=""
LOGIN_ITEM=""
TARGET_USER=""

usage() {
  cat <<'EOF'
Usage: scripts/install.sh [options]

Builds the app, installs it in Applications, adds the silky command and starts
the app. Run it again at any time to update.

  --one-click        Also allow switching power modes without a password
  --login-item       Also start the app when you log in
  --yes              Don't ask questions; optional extras are off unless given
  --no-launch        Don't start the app afterwards
  --dry-run          Show what would happen without changing anything

  --check            Check whether this Mac is ready, and what is installed
  --uninstall        Remove everything and restore your power settings

  --cli-only         Install only the silky command
  --copy             With --cli-only: copy the files instead of linking to them
  --setup-sudoers    Only add the password-free rule (--user NAME to choose who)
  --app-dir DIR      Applications folder to use
  --prefix DIR       Folder for the silky command (default: ~/.local/bin)
  --from APP         Install this app bundle instead of building one
EOF
}

say() { printf '%s\n' "$*"; }
die() { printf 'ERROR %s\n' "$*" >&2; exit 1; }
need() { [ "$#" -ge 2 ] && [ -n "$2" ] || die "$1 needs a value"; }

while [ "$#" -gt 0 ]; do
  case "$1" in
    --prefix) need "$@"; PREFIX="$2"; shift ;;
    --app-dir) need "$@"; APP_DIR="$2"; shift ;;
    --from) need "$@"; FROM="${2%/}"; shift ;;
    --user) need "$@"; TARGET_USER="$2"; shift ;;
    --copy) COPY=1 ;;
    --cli-only) MODE="cli" ;;
    --setup-sudoers) MODE="sudoers" ;;
    --check) MODE="check" ;;
    --uninstall) MODE="uninstall" ;;
    --one-click) ONE_CLICK=1 ;;
    --login-item) LOGIN_ITEM=1 ;;
    --yes) ASSUME_YES=1 ;;
    --no-launch) LAUNCH=0 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $1" ;;
  esac
  shift
done

silky() { /bin/bash "$ROOT/cli/silky" "$@"; }

have_swift() {
  xcode-select -p >/dev/null 2>&1 && xcrun --find swift >/dev/null 2>&1
}

pick_app_dir() {
  if [ -n "$APP_DIR" ]; then
    printf '%s\n' "$APP_DIR"
  elif [ -w /Applications ]; then
    printf '%s\n' /Applications
  else
    # Standard accounts can't write to /Applications.
    printf '%s\n' "${HOME}/Applications"
  fi
}

require_supported_mac() {
  [ "$(uname -s)" = "Darwin" ] || die "Silky Smooth Silicon only runs on macOS."
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = "1" ] || die "This Mac has an Intel processor. Silky needs Apple Silicon."
  major="$(sw_vers -productVersion | cut -d. -f1)"
  [ "$major" -ge 14 ] || die "macOS 14 or later is needed; this Mac has $(sw_vers -productVersion)."
}

ask() { # ask "question" -> 0 for yes
  if [ "$ASSUME_YES" = "1" ] || [ ! -t 0 ]; then return 1; fi
  printf '%s [y/N] ' "$1"
  read -r reply
  case "$reply" in y|Y|yes|YES|Yes) return 0 ;; *) return 1 ;; esac
}

# Link or copy the command. Never overwrites an unrelated tool called silky.
install_cli() {
  src="$1"
  dest="$PREFIX/silky"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    case "$(readlink "$dest" 2>/dev/null || true)$(head -n 2 "$dest" 2>/dev/null || true)" in
      *"Silky Smooth Silicon"*|*silky-smooth-silicon*) ;;
      *) say "NOTE  $dest belongs to another tool, so the silky command was not installed."; return 0 ;;
    esac
  fi
  if [ "$DRY_RUN" = "1" ]; then
    say "DRY   install the silky command at $dest"
    return 0
  fi
  mkdir -p "$PREFIX" 2>/dev/null && [ -w "$PREFIX" ] || die "Can't write to $PREFIX. Choose another folder with --prefix."
  # Remove first: writing through an old link would overwrite its target.
  rm -f "$dest"
  if [ "$COPY" = "1" ]; then
    share="${HOME}/.local/share/silky-smooth-silicon"
    rm -rf "$share"
    mkdir -p "$share"
    cp -R "$(dirname "$src")/." "$share/"
    cp "$share/silky" "$dest"
    chmod +x "$dest"
  else
    chmod +x "$src" 2>/dev/null || true
    ln -s "$src" "$dest"
  fi
  say "Installed the silky command: $dest"
  case ":$PATH:" in
    *":$PREFIX:"*) ;;
    *)
      say "      To use it in Terminal, run this once and open a new window:"
      say "      echo 'export PATH=\"$PREFIX:\$PATH\"' >> ~/.zprofile"
      ;;
  esac
}

install_app() {
  apps="$(pick_app_dir)"
  target="$apps/$APP_NAME"
  if [ "$DRY_RUN" = "1" ]; then
    [ -n "$FROM" ] || say "DRY   build the app"
    say "DRY   install $target"
    install_cli "$target/Contents/Resources/cli/silky"
    return 0
  fi

  if [ -z "$FROM" ]; then
    if have_swift; then
      /bin/bash "$ROOT/scripts/build-app.sh"
    elif [ ! -d "$ROOT/dist/$APP_NAME" ]; then
      die "Building needs Apple's free command line tools. Run: xcode-select --install
      When that finishes, run this installer again."
    fi
    FROM="$ROOT/dist/$APP_NAME"
  fi
  [ -d "$FROM" ] || die "No app found at $FROM"
  codesign --verify --deep --strict "$FROM" 2>/dev/null || die "$FROM is damaged or incomplete. Build it again."

  # Copy next to the target, then swap, so a failure keeps the old version.
  mkdir -p "$apps"
  staged="$apps/.silky-new.$$"
  previous="$apps/.silky-old.$$"
  trap 'rm -rf "$staged"' EXIT
  ditto "$FROM" "$staged"
  # Wait for the old version to quit, or macOS won't start the new one.
  pkill -x SilkySmoothSilicon 2>/dev/null || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x SilkySmoothSilicon >/dev/null || break
    sleep 0.3
  done
  if [ -d "$target" ]; then mv "$target" "$previous"; fi
  if ! mv "$staged" "$target"; then
    if [ -d "$previous" ]; then mv "$previous" "$target"; fi
    die "Couldn't install to $apps. The previous version was kept."
  fi
  rm -rf "$previous"
  say "Installed $target"
  install_cli "$target/Contents/Resources/cli/silky"

  if [ -z "$ONE_CLICK" ] && [ "$(silky permissions status)" != "on" ] \
    && ask "Switch power modes without typing your password? (asks for it once now)"; then
    ONE_CLICK=1
  fi
  if [ "$ONE_CLICK" = "1" ]; then
    silky permissions install || say "NOTE  You can turn this on later in the app, under Settings."
  fi
  if [ -z "$LOGIN_ITEM" ] && ask "Start Silky when you log in?"; then LOGIN_ITEM=1; fi
  if [ "$LOGIN_ITEM" = "1" ]; then
    "$target/Contents/MacOS/SilkySmoothSilicon" --register-login-item \
      || say "NOTE  You can turn this on later in the app, under Settings."
  fi
  if [ "$LAUNCH" = "1" ]; then
    open "$target"
    say "Silky is running. Look for its icon in the menu bar."
  fi
}

check() {
  say "macOS $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string)"
  if have_swift; then say "OK    Build tools are installed"; else say "NOTE  Build tools are missing. Run: xcode-select --install"; fi
  found=0
  for d in "$(pick_app_dir)" "${HOME}/Applications"; do
    a="$d/$APP_NAME"
    [ -d "$a" ] || continue
    found=1
    v="$(plutil -extract CFBundleShortVersionString raw "$a/Contents/Info.plist" 2>/dev/null || echo '?')"
    if codesign --verify --deep --strict "$a" 2>/dev/null; then
      say "OK    App $v at $a"
    else
      say "WARN  App $v at $a has a broken signature. Run this installer again."
    fi
  done
  [ "$found" = "1" ] || say "NOTE  The app is not installed"
  if [ -x "$PREFIX/silky" ]; then
    say "OK    Command at $PREFIX/silky"
  elif [ -L "$PREFIX/silky" ]; then
    say "WARN  $PREFIX/silky points to a file that is gone. Run this installer again."
  else
    say "NOTE  The silky command is not installed"
  fi
  case "$(silky permissions status)" in
    on) say "OK    Modes switch without a password" ;;
    outdated) say "WARN  The password-free rule is from version 1.0 and allows more than it should. Run: silky permissions install" ;;
    off) say "NOTE  Modes ask for your password. To change that: silky permissions install" ;;
  esac
}

require_supported_mac
case "$MODE" in
  install) install_app ;;
  cli) install_cli "$ROOT/cli/silky" ;;
  check) check ;;
  sudoers)
    set -- permissions install
    if [ -n "$TARGET_USER" ]; then set -- "$@" --user "$TARGET_USER"; fi
    if [ "$DRY_RUN" = "1" ]; then set -- "$@" --dry-run; fi
    silky "$@"
    ;;
  uninstall)
    set -- uninstall
    if [ "$ASSUME_YES" = "1" ]; then set -- "$@" --yes; fi
    if [ "$DRY_RUN" = "1" ]; then set -- "$@" --dry-run; fi
    silky "$@"
    ;;
esac
