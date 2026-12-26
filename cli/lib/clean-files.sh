#!/usr/bin/env bash
# Clean Up: personal files (old and large), temporary files, and the Trash.

SILKY_OLD_FILE_DAYS=90
SILKY_OLD_INSTALLER_DAYS=14
SILKY_LARGE_FILE_BYTES=500000000
SILKY_TEMP_DAYS=7

# The folders searched for old files. Only their top level is ever offered.
silky_old_file_folders() {
  for _name in Downloads Desktop; do
    if [ -d "${HOME}/${_name}" ]; then (cd -P "${HOME}/${_name}" 2>/dev/null && pwd) || true; fi
  done
}

# Days since a file, or anything in a folder, was changed, moved here or opened.
# Uses the change time: unlike the modification time it can't be older than the
# day the file arrived, so something unzipped today is never "old".
silky_unused_days() {
  _now="$(date +%s)"
  if [ "${SILKY_TEST:-0}" = "1" ]; then _now="${SILKY_TEST_NOW:-$_now}"; fi
  _last="$(find "$1" -print0 2>/dev/null | xargs -0 stat -f '%c' 2>/dev/null | sort -rn | head -n 1)"
  _opened="$(mdls -raw -name kMDItemLastUsedDate "$1" 2>/dev/null || true)"
  case "$_opened" in
    [0-9]*)
      _opened="$(date -j -f '%Y-%m-%d %H:%M:%S %z' "$_opened" +%s 2>/dev/null || echo 0)"
      if [ "$_opened" -gt "${_last:-0}" ]; then _last="$_opened"; fi
      ;;
  esac
  echo $(((_now - ${_last:-$_now}) / 86400))
}

# Personal files: never recommended, and moved to the Trash, not deleted.
silky_old_file_candidates() {
  silky_old_file_folders | while IFS= read -r _folder; do
    for _f in "$_folder"/*; do
      [ -e "$_f" ] && [ ! -L "$_f" ] && [ ! -e "$_f/.git" ] && silky_plain_path "$_f" || continue
      _limit="$SILKY_OLD_FILE_DAYS"
      _kind=""
      case "$_f" in
        *.dmg|*.pkg|*.mpkg|*.xip|*.iso|*.DMG|*.PKG|*.ISO)
          _limit="$SILKY_OLD_INSTALLER_DAYS"
          _kind="Installer. "
          ;;
      esac
      _days="$(silky_unused_days "$_f")"
      [ "$_days" -ge "$_limit" ] || continue
      printf '%s\t0\tfiles\t%s\t%sIn %s, not used for %s days.\t\n' "$_f" "$(basename "$_f")" "$_kind" "$(basename "$_folder")" "$_days"
    done
  done
}

silky_is_old_file_path() {
  [ -e "$1" ] && [ ! -L "$1" ] || return 1
  silky_old_file_folders | grep -Fxq -- "$(dirname "$1")"
}

# Big files anywhere in the home folder. Skips hidden folders and Library,
# which belong to apps, and folders that look like one file in Finder.
silky_large_file_candidates() {
  _home="$(cd -P "$HOME" && pwd)"
  _min="$SILKY_LARGE_FILE_BYTES"
  if [ "${SILKY_TEST:-0}" = "1" ]; then _min="${SILKY_TEST_LARGE:-$_min}"; fi
  find "$_home" -mindepth 1 \( -path "$_home/Library" -o -name '.*' -o -name node_modules -o -name venv \
    -o -name '*.app' -o -name '*.photoslibrary' -o -name '*.musiclibrary' -o -name '*.tvlibrary' -o -name '*.imovielibrary' \
    -o -name '*.fcpbundle' -o -name '*.logicx' -o -name '*.band' -o -name '*.sparsebundle' -o -name '*.xcarchive' \
    -o -name '*.utm' -o -name '*.pvm' -o -name '*.vmwarevm' \) -prune \
    -o -type f -size "+${_min}c" -print0 2>/dev/null | while IFS= read -r -d '' _f; do
    silky_plain_path "$_f" || continue
    _where="$(dirname "$_f")"
    printf '%s\t0\tlarge\t%s\tIn ~%s, changed %s.\t\n' "$_f" "$(basename "$_f")" "${_where#"$_home"}" "$(stat -f '%Sm' -t '%Y-%m-%d' "$_f")"
  done
}

silky_is_large_file_path() {
  [ -f "$1" ] && [ ! -L "$1" ] || return 1
  case "$1" in *"/../"*|"$(cd -P "$HOME" && pwd)/Library/"*) return 1 ;; "$(cd -P "$HOME" && pwd)/"*) return 0 ;; esac
  return 1
}

silky_personal_candidates() {
  for _name in Documents Downloads Desktop; do
    [ ! -d "${HOME}/${_name}" ] || silky_can_read "${HOME}/${_name}" || silky_blocked_row "${HOME}/${_name}"
  done
  silky_old_file_candidates
  silky_large_file_candidates
}

# --- Temporary files -------------------------------------------------------

silky_temp_dir() {
  _t="$(getconf DARWIN_USER_TEMP_DIR)"
  if [ "${SILKY_TEST:-0}" = "1" ]; then _t="${SILKY_TEST_TEMP:-/nonexistent}"; fi
  (cd -P "$_t" 2>/dev/null && pwd) || true
}

# macOS empties this folder too, but rarely on a Mac that is never restarted.
silky_temp_candidates() {
  _tmpdir="$(silky_temp_dir)"
  [ -n "$_tmpdir" ] || return 0
  find "$_tmpdir" -mindepth 1 -maxdepth 1 ! -name 'com.apple.*' ! -type l -print0 2>/dev/null \
    | xargs -0 du -sk 2>/dev/null | awk -F '\t' '$1 >= 1024 { print $2 }' | while IFS= read -r _f; do
      _days="$(silky_unused_days "$_f")"
      [ "$_days" -ge "$SILKY_TEMP_DAYS" ] || continue
      printf '%s\t1\ttemp\t%s\tLeft behind by an app %s days ago.\t\n' "$_f" "$(basename "$_f")" "$_days"
    done
}

silky_is_temp_path() {
  [ -e "$1" ] && [ ! -L "$1" ] && [ "$(dirname "$1")" = "$(silky_temp_dir)" ]
}

# --- Emptying the Trash ----------------------------------------------------

# Finder does it, because reading the Trash directly needs Full Disk Access.
silky_empty_trash() {
  _empty=0
  _yes=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --empty) _empty=1 ;;
      --dry-run) SILKY_DRY_RUN=1 ;;
      --yes) _yes=1 ;;
      *) silky_die "Usage: silky trash --empty   Permanently deletes everything in the Trash." ;;
    esac
    shift
  done
  [ "$_empty" = "1" ] || silky_die "Usage: silky trash --empty   Permanently deletes everything in the Trash."
  if silky_is_dry_run; then
    silky_info "DRY   empty the Trash"
    return 0
  fi
  silky_confirm "$_yes" "The Trash was not emptied." || return 0
  _rc=0
  _err="$("$OSASCRIPT_BIN" -e 'with timeout of 3600 seconds
    tell application "Finder" to if (count items of trash) > 0 then empty trash
  end timeout' 2>&1 >/dev/null)" || _rc=$?
  if [ "$_rc" -eq 0 ]; then
    silky_info "The Trash is empty."
    return 0
  fi
  case "$_err" in
    *-128*) silky_err "Cancelled."; return "$SILKY_EXIT_CANCELLED" ;;
    *-1743*) silky_die "macOS doesn't let Silky use Finder. Allow it in System Settings, Privacy & Security, Automation." ;;
  esac
  silky_die "Finder couldn't empty the Trash. ${_err}"
}
