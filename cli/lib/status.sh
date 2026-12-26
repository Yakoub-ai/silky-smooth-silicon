#!/usr/bin/env bash
# Workstation status summary.

silky_status_profile() {
  if silky_supports_powermode_key; then _key=powermode; else _key=lowpowermode; fi
  _value="$(silky_profile_value "$2" "$_key")"
  printf '%-13s%s %s  sleep %s  powernap %s\n' "$1" "$_key" "${_value:-unavailable}" \
    "$(silky_profile_value "$2" sleep)" \
    "$(silky_profile_value "$2" powernap)"
}

silky_status() {
  silky_load_power
  _mode="$(silky_current_powermode)"
  _gpu="$(silky_gpu_wired_limit)"

  printf 'Silky Smooth Silicon %s\n' "$SILKY_VERSION"
  printf 'Hardware     %s  (%s)\n' "$(silky_cpu_brand)" "$(silky_hw_model)"
  printf 'macOS        %s\n' "$(silky_macos_version)"
  printf 'RAM          %s GB unified memory\n' "$(($(silky_ram_mb) / 1024))"
  printf 'Power source %s\n' "$(silky_power_source)"
  if silky_has_battery; then
    printf 'Battery      %s%%\n' "$(silky_battery_percent)"
  else
    printf 'Battery      No battery (desktop Mac)\n'
  fi
  printf 'Active mode  %s\n' "$(silky_powermode_label "$_mode")"
  if silky_has_battery; then
    silky_status_profile 'On battery' 'Battery Power'
  fi
  silky_status_profile 'On adapter' 'AC Power'
  if silky_supports_high_power; then
    printf 'High Power   supported\n'
  else
    printf 'High Power   not supported on this Mac (Performance uses Automatic)\n'
  fi
  case "$_gpu" in
    0) printf 'GPU memory   macOS default\n' ;;
    unsupported) printf 'GPU memory   not adjustable\n' ;;
    *) printf 'GPU memory   limit raised to %s MB\n' "$_gpu" ;;
  esac
  printf 'SSD free     %s GB\n' "$(silky_ssd_free_gb)"
  printf 'Swap         %s MB used\n' "$(silky_swap_used_mb)"
  printf 'Memory       %s%% free, pressure %s\n' "$(silky_memory_free_pct)" "$(silky_memory_pressure)"
}

# Machine-readable facts for the menu bar app: key<TAB>value.
silky_capabilities() {
  silky_load_power
  _yn() { if "$@"; then echo 1; else echo 0; fi; }
  printf 'version\t%s\n' "$SILKY_VERSION"
  printf 'has_battery\t%s\n' "$(_yn silky_has_battery)"
  printf 'high_power\t%s\n' "$(_yn silky_supports_high_power)"
  printf 'gpu_limit\t%s\n' "$(silky_gpu_wired_limit)"
  printf 'simulators\t%s\n' "$(_yn silky_have_simctl)"
  printf 'permissions\t%s\n' "$(silky_permissions_status)"
  printf 'claude_days\t%s\n' "$(silky_claude_cleanup_days)"
  printf 'icloud_documents\t%s\n' "$(_yn silky_icloud_desktop_docs_on)"
}
