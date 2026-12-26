#!/usr/bin/env bash
# Clean Up: project folders, and build output that a project can recreate.

SILKY_ROOTS_FILE="${SILKY_SUPPORT_DIR}/project-folders.txt"
SILKY_IDLE_DAYS=14
SILKY_BUILD_NAMES="node_modules .build .next .nuxt .turbo .svelte-kit .angular .parcel-cache target build dist .venv venv"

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
