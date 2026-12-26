#!/usr/bin/env bash
# Hardware and capability detection. Never assume a flag exists.

SILKY_PM_CAP=""
SILKY_PM_CUSTOM=""
SILKY_PM_BATT=""

# Read pmset once per command. Call again after writing settings.
silky_load_power() {
  SILKY_PM_CAP="$(silky_pmset -g cap 2>/dev/null || true)"
  SILKY_PM_CUSTOM="$(silky_pmset -g custom 2>/dev/null || true)"
  SILKY_PM_BATT="$(silky_pmset -g batt 2>/dev/null || true)"
}

# silky_profile_value "Battery Power" powermode
silky_profile_value() {
  printf '%s\n' "$SILKY_PM_CUSTOM" | awk -v section="$1" -v key="$2" '
    /^[A-Za-z].*:$/ { insec = ($0 == section ":"); next }
    insec && $1 == key { print $2; exit }
  '
}

silky_has_battery() {
  case "$SILKY_PM_BATT" in
    *InternalBattery*) return 0 ;;
  esac
  return 1
}

silky_power_source() {
  if silky_has_battery; then
    case "$SILKY_PM_BATT" in
      *"'Battery Power'"*)
        printf '%s\n' "Battery Power"
        return
        ;;
    esac
  fi
  printf '%s\n' "AC Power"
}

# The tri-state powermode key (0 Automatic, 1 Low Power, 2 High Power).
# Matched as a whole word: "lowpowermode" also contains "powermode".
silky_supports_powermode_key() {
  printf '%s\n' "$SILKY_PM_CUSTOM" | grep -qw powermode
}

silky_supports_high_power() {
  if printf '%s\n' "$SILKY_PM_CAP" | grep -qw highpowermode; then
    return 0
  fi
  # `pmset -g cap` only describes the active power source. While on battery,
  # fall back to the key that Macs with High Power Mode expose.
  [ "$(silky_power_source)" = "Battery Power" ] && silky_supports_powermode_key
}

silky_battery_percent() {
  printf '%s\n' "$SILKY_PM_BATT" | sed -n 's/.*InternalBattery.*[^0-9]\([0-9][0-9]*\)%.*/\1/p' | head -n 1
}

silky_hw_model() {
  silky_sysctl_n hw.model || printf '%s\n' "unknown"
}

silky_cpu_brand() {
  silky_sysctl_n machdep.cpu.brand_string || printf '%s\n' "unknown"
}

silky_is_apple_silicon() {
  # Unlike uname -m, this is also right in a terminal running under Rosetta.
  [ "$(silky_sysctl_n hw.optional.arm64 || echo 0)" = "1" ]
}

silky_macos_version() {
  sw_vers -productVersion 2>/dev/null || printf '%s\n' "unknown"
}

silky_gpu_wired_limit() {
  silky_sysctl_n iogpu.wired_limit_mb || printf '%s\n' "unsupported"
}

silky_ssd_free_gb() {
  df -g "$HOME" 2>/dev/null | awk 'NR==2 {print $4}'
}

silky_ssd_total_gb() {
  df -g "$HOME" 2>/dev/null | awk 'NR==2 {print $2}'
}

silky_swap_usage() {
  silky_sysctl_n vm.swapusage || printf '%s\n' "unavailable"
}

silky_swap_used_mb() {
  silky_swap_usage | sed -n 's/.*used = \([0-9][0-9]*\).*/\1/p'
}

silky_memory_free_pct() {
  silky_sysctl_n kern.memorystatus_level || true
}

# Same scale as Activity Monitor's memory pressure graph.
silky_memory_pressure() {
  case "$(silky_sysctl_n kern.memorystatus_vm_pressure_level || true)" in
    1) printf '%s\n' "normal" ;;
    2) printf '%s\n' "elevated" ;;
    4) printf '%s\n' "critical" ;;
    *) printf '%s\n' "unknown" ;;
  esac
}

silky_current_powermode() {
  _source="$(silky_power_source)"
  if silky_supports_powermode_key; then
    silky_profile_value "$_source" powermode
  else
    silky_profile_value "$_source" lowpowermode
  fi
}

silky_powermode_label() {
  case "$1" in
    1) printf '%s\n' "Low Power" ;;
    2) printf '%s\n' "High Power" ;;
    *) printf '%s\n' "Automatic" ;;
  esac
}
