#!/usr/bin/env bash
# Spotlight exclusion status. macOS only lets people edit the exclusion list
# by hand, so this reports what is really indexed instead of guessing.
# Hidden folders (.build, .venv, .npm) are never indexed and need no action.

SILKY_SPOTLIGHT_URL="x-apple.systempreferences:com.apple.Spotlight-Settings.extension?privacy"

silky_spotlight_status() {
  _count="$(mdfind -onlyin "$1" -count 'kMDItemContentTypeTree == "public.item"' 2>/dev/null || true)"
  silky_is_number "$_count" || { echo unknown; return; }
  if [ "$_count" -gt 0 ]; then
    echo indexed
  elif [ -n "$(ls "$1" 2>/dev/null | head -n 1)" ]; then
    echo excluded
  else
    echo empty
  fi
}

# Rows: path  status(indexed|excluded|empty|unknown)
silky_spotlight_rows() {
  {
    silky_project_roots
    for _d in "${HOME}/Library/Developer/Xcode/DerivedData"; do
      if [ -d "$_d" ]; then printf '%s\n' "$_d"; fi
    done
  } | while IFS= read -r _dir; do
    printf '%s\t%s\n' "$_dir" "$(silky_spotlight_status "$_dir")"
  done
}

silky_spotlight() {
  case "${1:-}" in
    --tsv)
      silky_spotlight_rows
      return 0
      ;;
    --open)
      open "$SILKY_SPOTLIGHT_URL"
      return 0
      ;;
    "") ;;
    *) silky_die "Usage: silky spotlight [--open]" ;;
  esac
  _rows="$(silky_spotlight_rows)"
  if [ -z "$_rows" ]; then
    silky_info "No project folders found. Add one with: silky folders add <folder>"
    return 0
  fi
  printf '%s\n' "$_rows" | awk -F '\t' '{ printf "%-9s %s\n", $2, $1 }'
  case "$_rows" in
    *"${SILKY_TAB}indexed"*)
      printf '\nTo exclude an indexed folder, run: silky spotlight --open\n'
      printf 'Then click Search Privacy and drag the folder into the list.\n'
      ;;
  esac
}
