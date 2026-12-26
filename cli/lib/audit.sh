#!/usr/bin/env bash
# Read-only health check. The Report screen shows this text.

silky_dir_size() {
  _path="$1"
  if [ -d "$_path" ]; then
    du -sh "$_path" 2>/dev/null | awk '{print $1}'
  else
    printf '%s\n' "absent"
  fi
}

silky_defaults_read() {
  if silky_have defaults; then
    defaults read "$1" "$2" 2>/dev/null || true
  fi
}

silky_icloud_desktop_docs_on() {
  _desk="$(silky_defaults_read com.apple.finder FXICloudDriveDesktop)"
  _docs="$(silky_defaults_read com.apple.finder FXICloudDriveDocuments)"
  [ "$_desk" = "1" ] || [ "$_docs" = "1" ]
}

# "absent" (no file), "default" (not set, Claude keeps 30 days) or a number.
silky_claude_cleanup_days() {
  _claude="${HOME}/.claude/settings.json"
  if [ ! -f "$_claude" ]; then
    echo absent
    return
  fi
  _days="$(sed -n 's/.*"cleanupPeriodDays"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$_claude" | head -n 1)"
  echo "${_days:-default}"
}

silky_find_git_repos() {
  _root="$1"
  if [ -d "$_root" ]; then
    find "$_root" -maxdepth 5 -type d -name .git 2>/dev/null
  fi
}

silky_audit_power() {
  printf '\n== Power ==\n'
  if silky_supports_powermode_key; then _key=powermode; else _key=lowpowermode; fi
  if silky_has_battery; then
    if [ "$(silky_profile_value 'Battery Power' "$_key")" = "1" ]; then
      printf 'OK    Low Power Mode is on while on battery.\n'
    else
      printf 'NOTE  Low Power Mode is off on battery. For longer battery life: silky mode auto\n'
    fi
    if [ "$(silky_profile_value 'Battery Power' powernap)" = "1" ]; then
      printf 'NOTE  Power Nap wakes this Mac while it sleeps on battery. silky mode auto turns it off.\n'
    fi
  else
    printf 'OK    This Mac has no battery, so battery checks were skipped.\n'
  fi
  if silky_supports_high_power; then
    if [ "$(silky_profile_value 'AC Power' powermode)" = "2" ]; then
      printf 'OK    High Power Mode is on with the power adapter.\n'
    else
      printf 'NOTE  High Power Mode is available with the power adapter: silky mode auto\n'
    fi
  else
    printf 'OK    This Mac has no High Power Mode. Performance still runs at full speed.\n'
  fi
}

silky_audit_storage_memory() {
  printf '\n== Storage and memory ==\n'
  _ssd="$(silky_ssd_free_gb)"
  _total="$(silky_ssd_total_gb)"
  _ram_gb="$(($(silky_ram_mb) / 1024))"
  printf 'Free space: %s GB\n' "$_ssd"
  # Tune-Up asks for 60 GB free. A disk smaller than that cannot meet it, so
  # warn only when little of that smaller disk is left.
  if [ "${_total:-0}" -gt 0 ] && [ "${_total:-0}" -lt 60 ]; then
    if [ $(( ${_ssd:-0} * 5 )) -lt "${_total}" ]; then
      printf 'WARN  %s GB is free. Keep plenty of free space, so macOS has room when memory fills up.\n' "$_ssd"
    else
      printf 'OK    %s GB is free on this %s GB disk.\n' "$_ssd" "$_total"
    fi
  elif [ "${_ssd:-0}" -lt 60 ]; then
    printf 'WARN  %s GB is free. Keep 60 GB or more free, so macOS has room when memory fills up.\n' "$_ssd"
  else
    printf 'OK    %s GB is free. Keep 60 GB or more free, so macOS has room when memory fills up.\n' "$_ssd"
  fi

  _swap_used="$(silky_swap_used_mb)"
  if [ "${_swap_used:-0}" -gt 4096 ]; then
    printf 'WARN  This Mac is using %s MB of extra memory on disk. Restarting, or closing large apps, clears it.\n' "$_swap_used"
  else
    printf 'OK    Extra memory on disk: %s MB.\n' "${_swap_used:-0}"
  fi

  _pressure="$(silky_memory_pressure)"
  case "$_pressure" in
    elevated|critical) printf 'WARN  Memory pressure is %s (%s%% free). Close the apps listed below that you are not using.\n' "$_pressure" "$(silky_memory_free_pct)" ;;
    *) printf 'OK    Memory pressure is %s (%s%% free).\n' "$_pressure" "$(silky_memory_free_pct)" ;;
  esac
  printf 'Installed memory: %s GB\n' "$_ram_gb"
}

silky_audit_icloud() {
  printf '\n== iCloud Desktop and Documents ==\n'
  if silky_icloud_desktop_docs_on; then
    printf 'WARN  iCloud is syncing Desktop and Documents.\n'
    _found=0
    while IFS= read -r _repo; do
      [ -n "$_repo" ] || continue
      _found=1
      printf 'WARN  A project lives in a folder iCloud syncs: %s\n' "$(dirname "$_repo")"
    done <<EOF
$(silky_find_git_repos "${HOME}/Documents")
$(silky_find_git_repos "${HOME}/Desktop")
EOF
    if [ "$_found" = "0" ]; then
      printf 'OK    No projects found under Documents or Desktop.\n'
    else
      printf '      Keep projects in another folder, such as ~/Code. Syncing during a build can break the project.\n'
    fi
  else
    printf 'OK    iCloud is not syncing Desktop and Documents, or Silky could not tell.\n'
  fi
}

silky_audit_spotlight() {
  printf '\n== Spotlight ==\n'
  _rows="$(silky_spotlight_rows)"
  if [ -z "$_rows" ]; then
    printf 'OK    No project folders found.\n'
    return 0
  fi
  printf '%s\n' "$_rows" | awk -F '\t' '
    $2 == "indexed" { printf "NOTE  Spotlight indexes %s. Each build makes Spotlight work again.\n", $1; n++; next }
    { printf "OK    %-9s %s\n", $2, $1 }
    END { if (n) print "      To exclude them: silky spotlight --open, then Search Privacy." }'
}

silky_audit_leftovers() {
  printf '\n== Leftover files and background programs ==\n'
  printf '  Claude Code files                 %s\n' "$(silky_dir_size "${HOME}/.claude")"
  printf '  Codex files                       %s\n' "$(silky_dir_size "${HOME}/.codex")"
  printf '  npm downloads                     %s\n' "$(silky_dir_size "${HOME}/.npm")"
  printf '  Other downloaded files            %s\n' "$(silky_dir_size "${HOME}/.cache")"
  printf '  Xcode build data                  %s\n' "$(silky_dir_size "${HOME}/Library/Developer/Xcode/DerivedData")"
  printf '  iOS Simulator data                %s\n' "$(silky_dir_size "${HOME}/Library/Developer/CoreSimulator")"

  if silky_have tmutil; then
    printf 'Local copies macOS keeps for Time Machine:\n'
    tmutil listlocalsnapshots / 2>/dev/null | sed 's/^/  /'
    printf '  macOS deletes these by itself when space runs low.\n'
  fi

  if silky_have_simctl; then
    _booted="$(xcrun simctl list devices booted 2>/dev/null | grep -c '(Booted)' || true)"
    if [ "${_booted:-0}" -gt 0 ]; then
      printf 'NOTE  %s iOS Simulator(s) running. Stop them with: silky optimize --simulators\n' "$_booted"
    else
      printf 'OK    No iOS Simulators are running.\n'
    fi
  fi
  _orphans="$(silky_headless_pids | grep -c . || true)"
  if [ "${_orphans:-0}" -gt 0 ]; then
    printf 'NOTE  %s leftover test browser(s) running. Stop them with: silky optimize --headless\n' "$_orphans"
  else
    printf 'OK    No leftover test browsers.\n'
  fi

  if [ -d "/Applications/OrbStack.app" ]; then
    printf 'OK    OrbStack is installed.\n'
  elif [ -d "/Applications/Docker.app" ]; then
    printf 'NOTE  Docker Desktop is installed. It keeps memory reserved while it is open. Quit it when you are not using it.\n'
  else
    printf 'OK    Neither Docker Desktop nor OrbStack was found in Applications.\n'
  fi

  _days="$(silky_claude_cleanup_days)"
  case "$_days" in
    absent) ;;
    default) printf 'NOTE  Claude Code keeps chat history for 30 days. Seven days saves space.\n' ;;
    *) printf 'OK    Claude Code keeps chat history for %s days.\n' "$_days" ;;
  esac

  _rt="$(silky_defaults_read com.apple.universalaccess reduceTransparency)"
  _rm="$(silky_defaults_read com.apple.universalaccess reduceMotion)"
  if [ "${_rt:-0}" = "1" ]; then
    printf 'OK    Reduce transparency is on. Solid backgrounds are less work for the graphics chip.\n'
  else
    printf 'NOTE  Reduce transparency is off. Solid backgrounds are less work for the graphics chip. See Accessibility, then Display.\n'
  fi
  if [ "${_rm:-0}" = "1" ]; then
    printf 'OK    Reduce motion is on.\n'
  else
    printf 'NOTE  Reduce motion is off. Fewer animations is mostly a matter of taste.\n'
  fi

  printf 'Apps using the most memory:\n'
  if silky_have ps; then
    ps -axco rss,comm 2>/dev/null | awk 'NR==1 {next} {printf "%8.1f MB  %s\n", $1/1024, substr($0, index($0, $2))}' | sort -nr | head -n 8 | sed 's/^/  /'
  fi
}

silky_audit() {
  silky_load_power
  printf 'Silky Smooth Silicon report (read-only)\n'
  printf 'This Mac: %s (%s)\n' "$(silky_cpu_brand)" "$(silky_hw_model)"
  silky_audit_storage_memory
  silky_audit_power
  silky_audit_icloud
  silky_audit_spotlight
  silky_audit_leftovers
  printf '\nReport complete. Nothing was changed.\n'
}
