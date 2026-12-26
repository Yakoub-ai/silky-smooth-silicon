#!/usr/bin/env bash
# Review-then-clean. Scanning never changes anything. Cleaning rescans first
# and only accepts paths that the fresh scan still considers safe.
#
# Candidate rows are tab separated:
#   path  recommended(0|1)  group  title  note  blocker
# Scan rows add the size in KB after the path.

SILKY_TAB="$(printf '\t')"
SILKY_NEWLINE="
"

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

# silky_clean_candidates [1 to include personal files]
silky_clean_candidates() {
  silky_cache_candidates
  silky_temp_candidates
  silky_project_roots | while IFS= read -r _root; do
    silky_can_read "$_root" || silky_blocked_row "$_root"
  done
  silky_find_builds | while IFS= read -r _dir; do
    silky_build_candidate "$_dir"
  done
  if [ "${1:-0}" = "1" ]; then silky_personal_candidates; fi
}

# Add sizes (four folders at a time) and sort, largest first.
silky_clean_scan() {
  _rows="$(silky_clean_candidates "${1:-0}")"
  [ -n "$_rows" ] || return 0
  _sizes="$(printf '%s\n' "$_rows" | cut -f1 | tr '\n' '\0' | xargs -0 -n 1 -P 4 du -sk 2>/dev/null || true)"
  { printf '%s\n' "$_sizes"; echo "--"; printf '%s\n' "$_rows"; } | awk -F '\t' -v OFS='\t' '
    $0 == "--" { rows = 1; next }
    !rows { kb[$2] = $1 + 0; next }
    seen[$1]++ { next }
    # A big file inside an old folder is already covered by that folder.
    $3 == "files" { old[++olds] = $1 "/" }
    $3 == "large" { for (i = 1; i <= olds; i++) if (index($1, old[i]) == 1) next }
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
  _fresh="$(silky_clean_candidates)"
  # Only look at personal files when one was chosen.
  if printf '%s\n' "$_wanted" | awk -F '\t' 'NR == FNR { known[$1]; next } $0 != "" && !($0 in known) { exit 1 }' <(printf '%s\n' "$_fresh") -; then :; else
    _fresh="$_fresh
$(silky_personal_candidates)"
  fi
  _failed=0
  while IFS= read -r _want; do
    [ -n "$_want" ] || continue
    _row="$(printf '%s\n' "$_fresh" | awk -F '\t' -v p="$_want" '$1 == p { print; exit }')"
    _group="$(printf '%s\n' "$_row" | cut -f3)"
    case "$_group" in
      files) _safe=silky_is_old_file_path ;;
      large) _safe=silky_is_large_file_path ;;
      temp) _safe=silky_is_temp_path ;;
      *) _safe=silky_safe_to_remove ;;
    esac
    if [ -z "$_row" ] || ! "$_safe" "$_want"; then
      printf 'skipped\t0\t%s\tNot a cleanable item\n' "$_want"
      continue
    fi
    # Build folders are deleted whole, so check the name once more.
    case "$_group: $SILKY_BUILD_NAMES " in
      caches:*|files:*|large:*|temp:*|projects:*" $(basename "$_want") "*) ;;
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
    if [ "$_group" = "files" ] || [ "$_group" = "large" ]; then
      silky_trash_row "$_want" "$_before" || _failed=1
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
  _personal=0
  _yes=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) SILKY_DRY_RUN=1 ;;
      --tsv) _tsv=1 ;;
      --files) _personal=1 ;;
      --recommended) _action="recommended" ;;
      --paths-from-stdin) _action="stdin" ;;
      --yes) _yes=1 ;;
      *) silky_die "Unknown flag for silky clean: $1" ;;
    esac
    shift
  done

  _rc=0
  case "$_action" in
    list)
      if [ "$_tsv" = "1" ]; then
        silky_clean_scan "$_personal"
        return 0
      fi
      silky_info "Scanning. Nothing is changed."
      silky_clean_scan "$_personal" | awk -v old="$_personal" -F '\t' '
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
            print "It asks first. To skip the question, add --yes."
          }
          if (old) print "Old and large files are never recommended. Choose them in the app; they go to the Trash."
          else print "To also look for old and large personal files: silky clean --files"
          if (blocked) print "\nNOTE  macOS is blocking access to:" blocked "\n      Allow it in System Settings, Privacy & Security, Files & Folders."
        }'
      ;;
    recommended)
      _picked="$(silky_clean_scan | awk -F '\t' '$3 == 1 && $7 == "" { print $1 }')"
      if [ -z "$_picked" ]; then
        silky_info "Nothing recommended to clean."
        return 0
      fi
      silky_confirm "$_yes" "Nothing was cleaned." || return 0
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
