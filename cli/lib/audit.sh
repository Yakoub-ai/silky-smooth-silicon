#!/usr/bin/env bash
# Read-only developer workstation health check.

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
  printf '\n== Power profiles ==\n'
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
    printf 'OK    No battery; skipping battery checks.\n'
  fi
  if silky_supports_high_power; then
    if [ "$(silky_profile_value 'AC Power' powermode)" = "2" ]; then
      printf 'OK    High Power Mode is on with the power adapter.\n'
    else
      printf 'NOTE  High Power Mode is available with the power adapter: silky mode auto\n'
    fi
  else
    printf 'OK    This Mac has no High Power Mode; Automatic already runs at full speed.\n'
  fi
}

silky_audit_storage_memory() {
  printf '\n== Storage, swap, and memory pressure ==\n'
  _ssd="$(silky_ssd_free_gb)"
  _ram_gb="$(($(silky_ram_mb) / 1024))"
  printf 'SSD free space: %s GB\n' "$_ssd"
  if [ "${_ssd:-0}" -lt 60 ]; then
    printf 'WARN  SSD free space is below the 60-80 GB swap floor for unified memory. Free space before large local LLM or Xcode workloads.\n'
  elif [ "${_ssd:-0}" -lt 80 ]; then
    printf 'WARN  SSD free space is inside the 60-80 GB caution band. Keep headroom for swap.\n'
  else
    printf 'OK    SSD free space is above the 80 GB swap floor.\n'
  fi

  printf 'Swap usage: %s\n' "$(silky_swap_usage)"
  _swap_used="$(silky_swap_used_mb)"
  if [ "${_swap_used:-0}" -gt 4096 ]; then
    printf 'WARN  Swap used is %s MB. Restarting, or closing large apps, clears it.\n' "$_swap_used"
  else
    printf 'OK    Swap used is %s MB.\n' "${_swap_used:-0}"
  fi

  _pressure="$(silky_memory_pressure)"
  case "$_pressure" in
    elevated|critical) printf 'WARN  Memory pressure is %s (%s%% free). Close the apps listed below that you are not using.\n' "$_pressure" "$(silky_memory_free_pct)" ;;
    *) printf 'OK    Memory pressure is %s (%s%% free).\n' "$_pressure" "$(silky_memory_free_pct)" ;;
  esac
  printf 'Installed unified memory: %s GB\n' "$_ram_gb"
}

silky_audit_icloud() {
  printf '\n== iCloud Desktop & Documents ==\n'
  if silky_icloud_desktop_docs_on; then
    printf 'WARN  iCloud Desktop & Documents sync appears to be on.\n'
    _found=0
    while IFS= read -r _repo; do
      [ -n "$_repo" ] || continue
      _found=1
      printf 'WARN  Git repo lives in an iCloud-synced folder: %s\n' "$(dirname "$_repo")"
    done <<EOF
$(silky_find_git_repos "${HOME}/Documents")
$(silky_find_git_repos "${HOME}/Desktop")
EOF
    if [ "$_found" = "0" ]; then
      printf 'OK    No git repos found under ~/Documents or ~/Desktop.\n'
    else
      printf '      Move active repos to ~/Code or ~/Projects. iCloud file coordination breaks git.\n'
    fi
  else
    printf 'OK    iCloud Desktop & Documents sync is off, or could not be detected.\n'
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
    $2 == "indexed" { printf "NOTE  Spotlight indexes %s\n", $1; n++; next }
    { printf "OK    %-9s %s\n", $2, $1 }
    END { if (n) print "      To exclude them: silky spotlight --open, then Search Privacy." }'
}

silky_audit_bloat() {
  printf '\n== Bloat and zombie scan ==\n'
  printf '  ~/.claude                         %s\n' "$(silky_dir_size "${HOME}/.claude")"
  printf '  ~/.codex                          %s\n' "$(silky_dir_size "${HOME}/.codex")"
  printf '  ~/.npm                            %s\n' "$(silky_dir_size "${HOME}/.npm")"
  printf '  ~/.cache                          %s\n' "$(silky_dir_size "${HOME}/.cache")"
  printf '  Xcode DerivedData                 %s\n' "$(silky_dir_size "${HOME}/Library/Developer/Xcode/DerivedData")"
  printf '  CoreSimulator                     %s\n' "$(silky_dir_size "${HOME}/Library/Developer/CoreSimulator")"

  if silky_have tmutil; then
    printf 'APFS local snapshots:\n'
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
    printf 'NOTE  %s abandoned headless browser(s) running. Stop them with: silky optimize --headless\n' "$_orphans"
  else
    printf 'OK    No abandoned headless browsers.\n'
  fi

  if [ -d "/Applications/OrbStack.app" ]; then
    printf 'OK    OrbStack is installed.\n'
  elif [ -d "/Applications/Docker.app" ]; then
    printf 'NOTE  Docker Desktop is installed. OrbStack is usually lighter on Apple Silicon.\n'
  else
    printf 'OK    Neither Docker Desktop nor OrbStack was found in /Applications.\n'
  fi

  _days="$(silky_claude_cleanup_days)"
  case "$_days" in
    absent) ;;
    default) printf 'NOTE  Claude Code keeps chat history for 30 days (cleanupPeriodDays is not set).\n' ;;
    *) printf 'OK    Claude Code cleanupPeriodDays is %s.\n' "$_days" ;;
  esac

  _rt="$(silky_defaults_read com.apple.universalaccess reduceTransparency)"
  _rm="$(silky_defaults_read com.apple.universalaccess reduceMotion)"
  printf 'Accessibility reduceTransparency=%s reduceMotion=%s\n' "${_rt:-0}" "${_rm:-0}"
  if [ "${_rt:-0}" != "1" ]; then
    printf 'NOTE  Reduce Transparency (Liquid Glass / Tinted) can cut GPU work. See Accessibility → Display.\n'
  fi

  printf 'Top RAM consumers:\n'
  if silky_have ps; then
    ps -axco rss,comm 2>/dev/null | awk 'NR==1 {next} {printf "%8.1f MB  %s\n", $1/1024, substr($0, index($0, $2))}' | sort -nr | head -n 8 | sed 's/^/  /'
  fi
}

silky_audit() {
  silky_load_power
  printf 'Silky Smooth Silicon audit (read-only)\n'
  printf 'Hardware: %s (%s)\n' "$(silky_cpu_brand)" "$(silky_hw_model)"
  silky_audit_storage_memory
  silky_audit_power
  silky_audit_icloud
  silky_audit_spotlight
  silky_audit_bloat
  printf '\nAudit complete. No settings were changed.\n'
}
