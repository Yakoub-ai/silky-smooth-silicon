#!/usr/bin/env bash
# Review-then-clean. Scanning never changes anything. Cleaning rescans first
# and only accepts paths that the fresh scan still considers safe.
#
# Candidate rows are tab separated:
#   path  recommended(0|1)  group  title  note  blocker
# Scan rows add the size in KB after the path.

SILKY_ROOTS_FILE="${SILKY_SUPPORT_DIR}/project-folders.txt"
SILKY_IDLE_DAYS=14
SILKY_OLD_FILE_DAYS=90
SILKY_OLD_INSTALLER_DAYS=14
SILKY_TAB="$(printf '\t')"
SILKY_NEWLINE="
"

SILKY_BUILD_NAMES="node_modules .build .next .nuxt .turbo .svelte-kit .angular .parcel-cache target build dist .venv venv"

# Rows are split on tabs and line breaks, so a path containing one could be
# read as a different, shorter path. Such folders are never listed.
silky_plain_path() {
  case "$1" in *"$SILKY_TAB"*|*"$SILKY_NEWLINE"*) return 1 ;; esac
}

# macOS can block a folder even though it exists. Listing it is the only real
# test, and is also what makes macOS ask for permission the first time.
silky_can_read() {
  ls "$1" >/dev/null 2>&1
}

silky_blocked_row() {
  printf '%s\t0\tblocked\t%s\tmacOS is blocking access to this folder.\t\n' "$1" "$(basename "$1")"
}

silky_running() {
  pgrep -x "$1" >/dev/null 2>&1
}

# --- Project folders -------------------------------------------------------

silky_project_roots() {
  _seen=" "
  {
    for _name in Code Projects Developer Development dev src repos workspace git GitHub \
      Documents/GitHub Documents/Code Documents/Projects; do
      printf '%s\n' "${HOME}/${_name}"
    done
    if [ -f "$SILKY_ROOTS_FILE" ]; then cat "$SILKY_ROOTS_FILE"; fi
  } | while IFS= read -r _root; do
    [ -n "$_root" ] && [ -d "$_root" ] || continue
    _real="$(cd -P "$_root" 2>/dev/null && pwd)" || continue
    # ~/Code and ~/code are the same folder on a case-insensitive disk.
    _id="$(stat -f '%d:%i' "$_real")"
    case "$_seen" in *" $_id "*) continue ;; esac
    _seen="${_seen}${_id} "
    printf '%s\n' "$_real"
  done
}

silky_roots() {
  case "${1:-list}" in
    list) silky_project_roots ;;
    add)
      [ -d "${2:-}" ] || silky_die "Usage: silky folders add <existing folder>"
      _new="$(cd -P "$2" && pwd)"
      _home="$(cd -P "$HOME" && pwd)"
      case "$_home/" in
        "${_new%/}/"*) silky_die "Pick the folder that holds your projects, not your whole home folder or disk." ;;
      esac
      case "$_new/" in
        "$_home/Library/"*|/System/*|/Library/*|/Applications/*|/usr/*)
          silky_die "$_new is a system folder, so it can't be a project folder."
          ;;
      esac
      mkdir -p "$SILKY_SUPPORT_DIR"
      if ! grep -Fxq -- "$_new" "$SILKY_ROOTS_FILE" 2>/dev/null; then
        printf '%s\n' "$_new" >>"$SILKY_ROOTS_FILE"
      fi
      silky_info "Added $_new"
      ;;
    remove)
      [ -n "${2:-}" ] || silky_die "Usage: silky folders remove <folder>"
      if [ -f "$SILKY_ROOTS_FILE" ]; then
        grep -Fxv -- "$2" "$SILKY_ROOTS_FILE" >"${SILKY_ROOTS_FILE}.tmp" || true
        mv -f "${SILKY_ROOTS_FILE}.tmp" "$SILKY_ROOTS_FILE"
      fi
      silky_info "Removed $2"
      ;;
    *) silky_die "Usage: silky folders <list|add|remove> [folder]" ;;
  esac
}

# Days since anything in the project last changed.
silky_idle_days() {
  _newest="$(stat -f '%m' "$1" "$1"/* "$1"/src/* "$1"/.git/index "$1"/.git/HEAD \
    "$1"/../.git/index "$1"/../../.git/index 2>/dev/null | sort -rn | head -n 1)"
  echo $((($(date +%s) - ${_newest:-0}) / 86400))
}

# Print "tracked", "ignored", "untracked" or "unknown" for a build folder.
silky_git_state() {
  _git="$(silky_git_bin)" || { echo unknown; return; }
  _files="$("$_git" -c core.fsmonitor=false -C "$1" ls-files -- "$2" 2>/dev/null | head -n 1; exit "${PIPESTATUS[0]}")" \
    || { if [ -n "$_files" ]; then echo tracked; else echo unknown; fi; return; }
  if [ -n "$_files" ]; then
    echo tracked
  elif "$_git" -c core.fsmonitor=false -C "$1" check-ignore -q -- "$2" 2>/dev/null; then
    echo ignored
  else
    echo untracked
  fi
}

# Print one candidate row when a folder is provably regenerable build output.
# A name is never enough: the project file that recreates it must be there.
silky_build_candidate() {
  _dir="$1"
  _name="$(basename "$_dir")"
  _proj="$(dirname "$_dir")"
  _rec=1
  _note="Rebuilt by your next build."
  case "$_name" in
    node_modules)
      [ -f "$_proj/package.json" ] || return 0
      _note="Run your package manager's install command to get it back."
      _lock=0
      for _l in package-lock.json yarn.lock pnpm-lock.yaml bun.lock bun.lockb; do
        if [ -f "$_proj/$_l" ] || [ -f "$_proj/../$_l" ] || [ -f "$_proj/../../$_l" ]; then _lock=1; fi
      done
      if [ "$_lock" = "0" ]; then
        _rec=0
        _note="No lockfile found, so a reinstall may pick newer versions."
      fi
      ;;
    .build) [ -f "$_proj/Package.swift" ] || return 0 ;;
    .next|.nuxt|.turbo|.svelte-kit|.angular|.parcel-cache) [ -f "$_proj/package.json" ] || return 0 ;;
    target) [ -f "$_proj/Cargo.toml" ] || [ -f "$_proj/pom.xml" ] || return 0 ;;
    build) [ -f "$_proj/build.gradle" ] || [ -f "$_proj/build.gradle.kts" ] || return 0 ;;
    dist) [ -f "$_proj/package.json" ] || return 0 ;;
    .venv|venv)
      [ -f "$_dir/pyvenv.cfg" ] || return 0
      _rec=0
      _note="Python environment. You reinstall its packages yourself."
      ;;
    *) return 0 ;;
  esac

  _state="$(silky_git_state "$_proj" "$_name")"
  case "$_name:$_state" in
    *:tracked) return 0 ;;
    dist:ignored|build:ignored|target:ignored) ;;
    # These names are also used for hand-written files. Without git
    # confirming that they are ignored, leave them alone.
    dist:*|build:*|target:*) return 0 ;;
  esac

  _idle="$(silky_idle_days "$_proj")"
  if [ "$_idle" -lt "$SILKY_IDLE_DAYS" ]; then
    _rec=0
    _note="In recent use. $_note"
  fi
  printf '%s\t%s\tprojects\t%s\t%s\t\n' "$_dir" "$_rec" "$(basename "$_proj")/$_name" "$_note"
}

silky_find_builds() {
  silky_project_roots | while IFS= read -r _root; do
    set --
    for _n in $SILKY_BUILD_NAMES; do
      set -- "$@" -o -name "$_n"
    done
    shift # leading -o
    find "$_root" -mindepth 1 -maxdepth 7 \( -name .git -o -name Library -o -name '*.app' -o -name '*.photoslibrary' \) -prune \
      -o -type d \( "$@" \) -prune -print0 2>/dev/null || true
  done | while IFS= read -r -d '' _found; do
    if silky_plain_path "$_found"; then printf '%s\n' "$_found"; fi
  done | sort -u
}

# --- Caches ----------------------------------------------------------------

# silky_cache <path> <recommended> <title> <note> [process that must be closed]
silky_cache() {
  [ -d "$1" ] && [ ! -L "$1" ] && silky_plain_path "$1" || return 0
  [ -n "$(ls -A "$1" 2>/dev/null | head -n 1)" ] || return 0
  _blocker=""
  if [ -n "${5:-}" ] && silky_running "$5"; then _blocker="$5"; fi
  printf '%s\t%s\tcaches\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$_blocker"
}

silky_cache_candidates() {
  _lib="${HOME}/Library"
  _c="${_lib}/Caches"
  silky_cache "$_lib/Developer/Xcode/DerivedData" 1 "Xcode build data" "Xcode rebuilds it. The next build is slower." Xcode
  silky_cache "$_lib/Developer/CoreSimulator/Caches" 1 "Simulator caches" "Recreated when a simulator starts." Simulator
  silky_cache "$_lib/Developer/Xcode/iOS DeviceSupport" 0 "Xcode device support" "Copied again when you next connect that device." Xcode
  silky_cache "${HOME}/.npm/_cacache" 1 "npm downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.npm/_logs" 1 "npm logs" "Old install logs."
  silky_cache "$_c/Yarn" 1 "Yarn downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.bun/install/cache" 1 "Bun downloads" "Downloaded again when needed."
  silky_cache "$_c/pip" 1 "pip downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.cache/pip" 1 "pip downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.cache/uv" 1 "uv downloads" "Downloaded again when needed."
  silky_cache "$_c/Homebrew" 1 "Homebrew downloads" "Installed apps are not affected."
  silky_cache "$_c/CocoaPods" 1 "CocoaPods downloads" "Downloaded again when needed."
  silky_cache "$_c/org.swift.swiftpm" 1 "Swift package downloads" "Downloaded again when needed."
  silky_cache "$_c/go-build" 1 "Go build cache" "Rebuilt by your next build."
  silky_cache "${HOME}/.cargo/registry/cache" 1 "Cargo downloads" "Downloaded again when needed."
  silky_cache "${HOME}/.gradle/caches" 0 "Gradle caches" "Large to download again."
  silky_cache "$_lib/Logs" 0 "App logs" "Activity and crash logs. Useful only when something goes wrong."
  silky_cache "$_c/ms-playwright" 0 "Playwright browsers" "Run 'playwright install' to get them back."
  silky_cache "$_c/Google/Chrome" 0 "Chrome cache" "Sites load slower at first. Logins and history stay." "Google Chrome"
  silky_cache "$_c/BraveSoftware" 0 "Brave cache" "Sites load slower at first. Logins and history stay." "Brave Browser"
  silky_cache "$_c/Firefox" 0 "Firefox cache" "Sites load slower at first. Logins and history stay." firefox

  # Everything else is only ever offered, never recommended. Skipped entirely:
  # Apple's own caches, and JetBrains/Google IDE folders, which keep local
  # file history inside Caches.
  for _d in "$_c"/*; do
    case "$(basename "$_d")" in
      com.apple.*|JetBrains|Google|CloudKit|GeoServices|FamilyCircle|GameKit|PassKit|Animoji) continue ;;
      Yarn|pip|Homebrew|CocoaPods|org.swift.swiftpm|go-build|ms-playwright|BraveSoftware|Firefox) continue ;;
    esac
    silky_cache "$_d" 0 "$(basename "$_d")" "App cache. Quit the app first; most apps rebuild it."
  done
}

# --- Old files -------------------------------------------------------------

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
    if ! silky_can_read "$_folder"; then
      silky_blocked_row "$_folder"
      continue
    fi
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

silky_trash() {
  if [ "${SILKY_TEST:-0}" = "1" ]; then
    # The real call ignores HOME and would fill the tester's own Trash.
    mkdir -p "${HOME}/.Trash" && mv -n "$1" "${HOME}/.Trash/"
    return
  fi
  "$OSASCRIPT_BIN" -l JavaScript - "$1" >/dev/null 2>&1 <<'JXA'
function run(argv) {
  ObjC.import("Foundation");
  var url = $.NSURL.fileURLWithPath(argv[0]);
  if (!$.NSFileManager.defaultManager.trashItemAtURLResultingItemURLError(url, null, null)) {
    throw new Error("could not move to the Trash");
  }
}
JXA
}

# silky_clean_candidates [1 to include old files]
silky_clean_candidates() {
  silky_cache_candidates
  if [ "${1:-0}" = "1" ]; then silky_old_file_candidates; fi
  silky_project_roots | while IFS= read -r _root; do
    silky_can_read "$_root" || silky_blocked_row "$_root"
  done
  silky_find_builds | while IFS= read -r _dir; do
    silky_build_candidate "$_dir"
  done
}

# Add sizes (four folders at a time) and sort, largest first.
silky_clean_scan() {
  _rows="$(silky_clean_candidates "${1:-0}")"
  [ -n "$_rows" ] || return 0
  _sizes="$(printf '%s\n' "$_rows" | cut -f1 | tr '\n' '\0' | xargs -0 -n 1 -P 4 du -sk 2>/dev/null || true)"
  { printf '%s\n' "$_sizes"; echo "--"; printf '%s\n' "$_rows"; } | awk -F '\t' -v OFS='\t' '
    $0 == "--" { rows = 1; next }
    !rows { kb[$2] = $1 + 0; next }
    $3 == "blocked" { print $1, 0, $2, $3, $4, $5, $6; next }
    # Hide clutter: small app caches and anything under 1 MB.
    kb[$1] < 1024 { next }
    $5 ~ /^App cache/ && kb[$1] < 51200 { next }
    { print $1, kb[$1], $2, $3, $4, $5, $6 }
  ' | sort -t "$SILKY_TAB" -k2,2 -rn
}

# --- Removal ---------------------------------------------------------------

# Last line of defence before rm. The path must be a real folder, reached
# without symlinks, inside the home folder or a project folder.
silky_safe_to_remove() {
  _p="$1"
  case "$_p" in
    /*/../*|*/..|*/./*|*/) return 1 ;;
    /*) ;;
    *) return 1 ;;
  esac
  [ -d "$_p" ] && [ ! -L "$_p" ] || return 1
  _parent="$(cd -P "$(dirname "$_p")" 2>/dev/null && pwd)" || return 1
  _realp="$_parent/$(basename "$_p")"
  _realhome="$(cd -P "$HOME" && pwd)"
  [ "$_realp" != "$_realhome" ] || return 1
  # Never a folder directly in home, such as ~/Documents.
  [ "$_parent" != "$_realhome" ] || return 1
  case "$_realp" in "$_realhome"/*) return 0 ;; esac
  _ok=1
  while IFS= read -r _r; do
    [ -n "$_r" ] || continue
    case "$_realp" in "$_r"/*) _ok=0 ;; esac
  done <<EOF
$(silky_project_roots)
EOF
  return "$_ok"
}

# Reads paths on stdin. Prints: result kb path reason
# where result is removed, trashed, would-remove, skipped or failed.
silky_clean_apply() {
  _wanted="$(cat)"
  # Only look in personal folders when something in them was chosen.
  _old=0
  while IFS= read -r _folder; do
    case "$_wanted" in *"${_folder:-//}/"*) _old=1 ;; esac
  done <<EOF
$(silky_old_file_folders)
EOF
  _fresh="$(silky_clean_candidates "$_old")"
  _failed=0
  while IFS= read -r _want; do
    [ -n "$_want" ] || continue
    _row="$(printf '%s\n' "$_fresh" | awk -F '\t' -v p="$_want" '$1 == p { print; exit }')"
    _group="$(printf '%s\n' "$_row" | cut -f3)"
    if [ "$_group" = "files" ]; then _safe=silky_is_old_file_path; else _safe=silky_safe_to_remove; fi
    if [ -z "$_row" ] || ! "$_safe" "$_want"; then
      printf 'skipped\t0\t%s\tNot a cleanable item\n' "$_want"
      continue
    fi
    # Build folders are deleted whole, so check the name once more.
    case "$_group: $SILKY_BUILD_NAMES " in
      caches:*|files:*|projects:*" $(basename "$_want") "*) ;;
      *) printf 'skipped\t0\t%s\tNot a cleanable item\n' "$_want"; continue ;;
    esac
    _block="$(printf '%s\n' "$_row" | cut -f6)"
    if [ -n "$_block" ]; then
      printf 'skipped\t0\t%s\tQuit %s first\n' "$_want" "$_block"
      continue
    fi
    _before="$(du -sk "$_want" 2>/dev/null | cut -f1)" || true
    if silky_is_dry_run; then
      printf 'would-remove\t%s\t%s\t\n' "${_before:-0}" "$_want"
      continue
    fi
    if [ "$_group" = "files" ]; then
      if silky_trash "$_want" && [ ! -e "$_want" ]; then
        printf 'trashed\t%s\t%s\t\n' "${_before:-0}" "$_want"
      else
        _failed=1
        printf 'failed\t0\t%s\tCould not be moved to the Trash\n' "$_want"
      fi
      continue
    fi
    if [ "$_group" = "caches" ]; then
      # Keep the cache folder itself; some apps expect it to exist.
      find "$_want" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
      _left="$(ls -A "$_want" 2>/dev/null | head -n 1)"
    else
      rm -rf "$_want" 2>/dev/null || true
      _left=""
      if [ -e "$_want" ]; then _left=1; fi
    fi
    if [ -n "$_left" ]; then
      _failed=1
      _after="$(du -sk "$_want" 2>/dev/null | cut -f1)" || true
      printf 'failed\t%s\t%s\tSome files are in use or protected\n' "$((${_before:-0} - ${_after:-0}))" "$_want"
    else
      printf 'removed\t%s\t%s\t\n' "${_before:-0}" "$_want"
    fi
  done <<EOF
$_wanted
EOF
  return "$_failed"
}

silky_clean_print_results() {
  awk -F '\t' '
    function human(kb) {
      if (kb >= 1048576) return sprintf("%.1f GB", kb / 1048576)
      return sprintf("%.0f MB", kb / 1024)
    }
    { printf "%-13s %9s  %s%s\n", $1, human($2), $3, ($4 ? "  (" $4 ")" : "") ; total += $2 }
    $1 == "would-remove" { dry = 1 }
    END { printf "\n%s about %s.\n", (dry ? "Would free" : "Freed"), human(total) }
  '
}

silky_clean() {
  _action="list"
  _tsv=0
  _with_old=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) SILKY_DRY_RUN=1 ;;
      --tsv) _tsv=1 ;;
      --old-files) _with_old=1 ;;
      --recommended) _action="recommended" ;;
      --paths-from-stdin) _action="stdin" ;;
      *) silky_die "Unknown flag for silky clean: $1" ;;
    esac
    shift
  done

  _rc=0
  case "$_action" in
    list)
      if [ "$_tsv" = "1" ]; then
        silky_clean_scan "$_with_old"
        return 0
      fi
      silky_info "Scanning. Nothing is changed."
      silky_clean_scan "$_with_old" | awk -v old="$_with_old" -F '\t' '
        function human(kb) {
          if (kb >= 1048576) return sprintf("%.1f GB", kb / 1048576)
          return sprintf("%.0f MB", kb / 1024)
        }
        $4 == "blocked" { blocked = blocked "\n      " $1; next }
        {
          n++
          mark = $7 ? "[-]" : ($3 == 1 ? "[x]" : "[ ]")
          printf "%s %9s  %-34s %s\n", mark, human($2), $5, ($7 ? "Quit " $7 " first." : $6)
          printf "%15s%s\n", "", $1
          all += $2; if ($3 == 1 && !$7) rec += $2
        }
        END {
          if (!n) print "Nothing worth cleaning."
          else {
            printf "\n[x] recommended: about %s. Everything listed: about %s.\n", human(rec), human(all)
            print "Clean the recommended items with: silky clean --recommended"
          }
          if (old) print "Old files are never recommended. Choose them in the app; they go to the Trash."
          else print "To also look for old files in Downloads and Desktop: silky clean --old-files"
          if (blocked) print "\nNOTE  macOS is blocking access to:" blocked "\n      Allow it in System Settings, Privacy & Security, Files & Folders."
        }'
      ;;
    recommended)
      _picked="$(silky_clean_scan | awk -F '\t' '$3 == 1 && $7 == "" { print $1 }')"
      if [ -z "$_picked" ]; then
        silky_info "Nothing recommended to clean."
        return 0
      fi
      _results="$(printf '%s\n' "$_picked" | silky_clean_apply)" || _rc=$?
      if [ "$_tsv" = "1" ]; then printf '%s\n' "$_results"; else printf '%s\n' "$_results" | silky_clean_print_results; fi
      return "$_rc"
      ;;
    stdin)
      silky_clean_apply || _rc=$?
      return "$_rc"
      ;;
  esac
}
