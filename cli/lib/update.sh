#!/usr/bin/env bash
# Updates from GitHub releases, using the same installer as a new install.

SILKY_DOWNLOAD_URL="${SILKY_DOWNLOAD_URL:-https://github.com/Yakoub-ai/silky-smooth-silicon/releases/latest/download}"

silky_latest_version() {
  _latest="$(curl -fsSL --max-time 20 "$SILKY_DOWNLOAD_URL/version.txt" 2>/dev/null)" || return 1
  case "$_latest" in ''|*[!0-9.]*) return 1 ;; esac
  printf '%s\n' "$_latest"
}

silky_is_newer() { # is version $1 newer than $2?
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]
}

silky_update() {
  case "${1:-}" in ''|--check) ;; *) silky_die "Usage: silky update [--check]" ;; esac
  _new="$(silky_latest_version)" || silky_die "Couldn't check for updates. Try again later."
  if ! silky_is_newer "$_new" "$SILKY_VERSION"; then
    if [ "${1:-}" = "--check" ]; then printf 'current\t%s\n' "$SILKY_VERSION"; else silky_info "Silky $SILKY_VERSION is the latest version."; fi
    return 0
  fi
  if [ "${1:-}" = "--check" ]; then
    printf 'available\t%s\n' "$_new"
    return 0
  fi
  _bundle="${SILKY_ROOT%/Contents/Resources/cli}"
  case "$_bundle" in
    "$SILKY_ROOT") silky_die "This copy isn't part of the app. Get the new version from https://github.com/Yakoub-ai/silky-smooth-silicon" ;;
  esac
  export SILKY_DOWNLOAD_URL
  /bin/bash "$_bundle/Contents/Resources/install.sh" --app-dir "$(dirname "$_bundle")" --yes
}
