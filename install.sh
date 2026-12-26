#!/bin/bash
# Download and install the latest release of Silky Smooth Silicon:
#
#   curl -fsSL https://raw.githubusercontent.com/Yakoub-ai/silky-smooth-silicon/main/install.sh | bash
#
# Nothing else is needed, not even Apple's developer tools. Options go after
# "bash -s --", for example --check or --uninstall; see scripts/install.sh.
# To build from source instead, run scripts/install.sh.
set -eu

die() { printf 'ERROR %s\n' "$*" >&2; exit 1; }

# In a function, so a download that stops halfway runs nothing.
main() {
  url="${SILKY_DOWNLOAD_URL:-https://github.com/Yakoub-ai/silky-smooth-silicon/releases/latest/download}"
  zip="Silky-Smooth-Silicon.zip"

  [ "$(uname -s)" = "Darwin" ] || die "Silky Smooth Silicon only runs on macOS."
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = "1" ] || die "This Mac has an Intel processor. Silky needs Apple Silicon."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "macOS 14 or later is needed; this Mac has $(sw_vers -productVersion)."

  tmp="$(mktemp -d "${TMPDIR:-/tmp}/silky-install.XXXXXX")"
  trap 'rm -rf "$tmp"' EXIT
  echo "Downloading Silky Smooth Silicon…"
  curl -fsSL --retry 2 -o "$tmp/$zip" "$url/$zip" || die "The download failed. Check your connection and try again."
  curl -fsSL --retry 2 -o "$tmp/$zip.sha256" "$url/$zip.sha256" || die "The download failed. Check your connection and try again."
  (cd "$tmp" && shasum -a 256 -c "$zip.sha256" >/dev/null 2>&1) || die "The download is damaged. Try again."
  ditto -x -k "$tmp/$zip" "$tmp/app"

  app="$tmp/app/Silky Smooth Silicon.app"
  installer="$app/Contents/Resources/scripts/install.sh"
  [ -f "$installer" ] || die "The download is incomplete. Try again."
  for option in "$@"; do
    # The download is deleted afterwards, so the command can't link to it.
    if [ "$option" = "--cli-only" ]; then set -- "$@" --copy; fi
  done

  # When piped into bash, stdin is this script, so questions use the terminal.
  if { : </dev/tty; } 2>/dev/null; then
    /bin/bash "$installer" --from "$app" "$@" </dev/tty
  else
    /bin/bash "$installer" --from "$app" "$@" </dev/null
  fi
}

main "$@"; exit
