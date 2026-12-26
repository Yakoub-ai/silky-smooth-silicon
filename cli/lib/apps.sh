#!/usr/bin/env bash
# Installed apps, and removing one together with the files it left behind.
# Everything goes to the Trash, so a mistake can be put back.

# Most disks ignore case, so names are compared in lower case.
silky_lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

silky_app_paths() {
  _own_id="$(silky_lower "$SILKY_BUNDLE_ID")"
  for _folder in "${SILKY_APPS_DIR:-/Applications}" "${HOME}/Applications"; do
    [ -d "$_folder" ] || continue
    find "$_folder" -mindepth 1 -maxdepth 2 -name '*.app' -prune -type d -print0 2>/dev/null
  done | while IFS= read -r -d '' _app; do
    silky_plain_path "$_app" || continue
    # "..app" would make "." the app's name, and all of Library its leftovers.
    case "$(basename "$_app")" in .*) continue ;; esac
    # Apple's apps can't be removed, and Silky has its own uninstaller.
    case "$(silky_lower "$(silky_app_id "$_app")")" in com.apple.*|"$_own_id") continue ;; esac
    printf '%s\n' "$_app"
  done
}

silky_app_id() {
  plutil -extract CFBundleIdentifier raw -o - "$1/Contents/Info.plist" 2>/dev/null || true
}

silky_app_is_open() {
  ps -axo comm= 2>/dev/null | grep -Fq -- "$1/Contents/"
}

# Rows in the same format as silky clean: path kb 0 apps name note blocker
silky_app_rows() {
  _apps="$(silky_app_paths)"
  [ -n "$_apps" ] || return 0
  _sizes="$(printf '%s\n' "$_apps" | tr '\n' '\0' | xargs -0 -n 1 -P 4 du -sk 2>/dev/null || true)"
  printf '%s\n' "$_apps" | while IFS= read -r _app; do
    _kb="$(printf '%s\n' "$_sizes" | awk -F '\t' -v p="$_app" '$2 == p { print $1; exit }')"
    _name="$(basename "$_app" .app)"
    _opened="$(mdls -raw -name kMDItemLastUsedDate "$_app" 2>/dev/null | cut -c1-10)"
    case "$_opened" in [0-9]*) _note="Last opened $_opened." ;; *) _note="No record of it being opened." ;; esac
    _open=""
    if silky_app_is_open "$_app"; then _open="$_name"; fi
    printf '%s\t%s\t0\tapps\t%s\t%s\t%s\n' "$_app" "${_kb:-0}" "$_name" "$_note" "$_open"
  done | sort -t "$SILKY_TAB" -k2,2 -rn
}

# Files in Library that carry exactly this app's identifier or name.
silky_app_leftovers() {
  _id="$(silky_app_id "$1")"
  _name="$(basename "$1" .app)"
  # A second copy of the app still needs them.
  _copies="$(silky_app_paths | while IFS= read -r _other; do silky_app_id "$_other"; done | grep -Fixc -- "$_id" || true)"
  [ "$_copies" -le 1 ] || return 0
  _l="${HOME}/Library"
  {
    case "$_id" in
      *[!A-Za-z0-9._-]*|.*|*..*) ;;
      *.*)
        for _p in "Application Support/$_id" "Caches/$_id" "Containers/$_id" "Application Scripts/$_id" "HTTPStorages/$_id" \
          "HTTPStorages/$_id.binarycookies" "WebKit/$_id" "Logs/$_id" "Preferences/$_id.plist" "LaunchAgents/$_id.plist" \
          "Saved Application State/$_id.savedState"; do
          printf '%s\n' "$_l/$_p"
        done
        ;;
    esac
    # macOS keeps its own data under these names.
    case "$(silky_lower "$_name")" in
      .*|com.apple.*|apple|addressbook|clouddocs|dock|icloud|knowledge|mobilesync) ;;
      *) printf '%s\n' "$_l/Application Support/$_name" "$_l/Caches/$_name" "$_l/Logs/$_name" ;;
    esac
  } | while IFS= read -r _p; do
    if [ -e "$_p" ] && [ ! -L "$_p" ]; then printf '%s\n' "$_p"; fi
  done
}

silky_app_remove() {
  _app="${1%/}"
  _yes="${2:-0}"
  silky_app_paths | grep -Fxq -- "$_app" || silky_die "Silky can't remove $_app. Run 'silky apps' to see which apps it can."
  _name="$(basename "$_app" .app)"
  if silky_app_is_open "$_app"; then silky_die "Quit $_name first."; fi
  if ! silky_is_dry_run; then
    silky_confirm "$_yes" "Nothing was removed." || return 0
  fi

  _all="$_app
$(silky_app_leftovers "$_app")"
  _failed=0
  while IFS= read -r _p; do
    [ -n "$_p" ] || continue
    _kb="$(du -sk "$_p" 2>/dev/null | cut -f1)" || true
    if silky_is_dry_run; then
      printf 'would-remove\t%s\t%s\t\n' "${_kb:-0}" "$_p"
    elif ! silky_trash_row "$_p" "$_kb"; then
      _failed=1
      # Without the app gone, its settings are still needed.
      if [ "$_p" = "$_app" ]; then break; fi
    fi
  done <<EOF
$_all
EOF
  return "$_failed"
}

silky_apps() {
  case "${1:-list}" in
    list)
      silky_app_rows | awk -F '\t' '{ printf "%9s  %-30s %s%s\n", ($2 >= 1048576 ? sprintf("%.1f GB", $2 / 1048576) : sprintf("%.0f MB", $2 / 1024)), $5, $6, ($7 ? " Open now." : "") }
        END { print "\nRemove one with: silky apps remove \"/Applications/Name.app\"" }'
      ;;
    --tsv) silky_app_rows ;;
    remove)
      shift
      _app=""
      _yes=0
      while [ "$#" -gt 0 ]; do
        case "$1" in
          --dry-run) SILKY_DRY_RUN=1 ;;
          --yes) _yes=1 ;;
          -*) silky_die "Unknown flag for silky apps remove: $1" ;;
          *)
            [ -z "$_app" ] || silky_die "Usage: silky apps remove <app> [--dry-run] [--yes]"
            _app="$1"
            ;;
        esac
        shift
      done
      [ -n "$_app" ] || silky_die "Usage: silky apps remove <app> [--dry-run] [--yes]"
      silky_app_remove "$_app" "$_yes"
      ;;
    *) silky_die "Usage: silky apps [remove <app>]" ;;
  esac
}
