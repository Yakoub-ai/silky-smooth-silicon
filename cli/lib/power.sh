#!/usr/bin/env bash
# Power modes. macOS keeps separate settings for battery and power adapter and
# switches between them itself, so every mode is written per power source.

SILKY_PLAN=""

# Queue one pmset change. Skips keys this Mac does not have for that power
# source, and values that are already set.
silky_plan_pmset() {
  _scope="$1"
  _key="$2"
  _value="$3"
  case "$_scope" in
    -b) _section="Battery Power" ;;
    *) _section="AC Power" ;;
  esac
  _current="$(silky_profile_value "$_section" "$_key")"
  if [ -z "$_current" ] || [ "$_current" = "$_value" ]; then
    return 0
  fi
  SILKY_PLAN="${SILKY_PLAN}$(silky_join_quoted "$PMSET_BIN" "$_scope" "$_key" "$_value")
"
}

silky_plan_powermode() {
  _scope="$1"
  _value="$2"
  if silky_supports_powermode_key; then
    if [ "$_value" = "2" ] && ! silky_supports_high_power; then
      _value=0
    fi
    silky_plan_pmset "$_scope" powermode "$_value"
  elif [ "$_value" = "1" ]; then
    silky_plan_pmset "$_scope" lowpowermode 1
  else
    silky_plan_pmset "$_scope" lowpowermode 0
  fi
}

silky_plan_gpu_limit() {
  _current="$(silky_gpu_wired_limit)"
  if [ "$_current" = "unsupported" ]; then
    silky_info "This Mac has no adjustable GPU memory limit; skipping it."
    return 0
  fi
  if [ "$_current" != "$1" ]; then
    SILKY_PLAN="${SILKY_PLAN}$(silky_join_quoted "$SYSCTL_BIN" "iogpu.wired_limit_mb=$1")
"
  fi
}

# silky_plan_mode <battery|balanced|performance> <-b|-c>
silky_plan_mode() {
  case "$1" in
    battery)
      silky_plan_powermode "$2" 1
      silky_plan_pmset "$2" powernap 0
      silky_plan_pmset "$2" lessbright 1
      silky_plan_pmset "$2" sleep 1
      ;;
    balanced)
      # These are Apple's own defaults.
      silky_plan_powermode "$2" 0
      silky_plan_pmset "$2" powernap 1
      silky_plan_pmset "$2" lessbright 1
      silky_plan_pmset "$2" sleep 1
      ;;
    performance)
      silky_plan_powermode "$2" 2
      silky_plan_pmset "$2" lessbright 0
      if [ "$2" = "-c" ]; then
        # Never disable sleep on battery: a closed bag would drain it.
        silky_plan_pmset "$2" sleep 0
        silky_plan_pmset "$2" womp 1
      fi
      ;;
  esac
}

# Remember the settings from before Silky's first change, for `silky reset`.
silky_save_original_power() {
  _saved="${SILKY_SUPPORT_DIR}/original-power.txt"
  if silky_is_dry_run || [ -e "$_saved" ]; then
    return 0
  fi
  # A sudoers rule without a saved copy means version 1.0 already changed
  # things. Those are not the originals, so reset falls back to defaults.
  if [ -e "$SILKY_SUDOERS_FILE" ]; then
    return 0
  fi
  mkdir -p "$SILKY_SUPPORT_DIR"
  printf '%s\n' "$SILKY_PM_CUSTOM" >"$_saved"
}

silky_commit_plan() {
  if [ -z "$SILKY_PLAN" ]; then
    silky_info "Already set. Nothing to change."
    return 0
  fi
  silky_save_original_power
  _plan="$SILKY_PLAN"
  SILKY_PLAN=""
  _commit_rc=0
  silky_privileged_batch <<EOF || _commit_rc=$?
$_plan
EOF
  if ! silky_is_dry_run; then
    silky_load_power
  fi
  return "$_commit_rc"
}

silky_scopes() {
  case "$1" in
    current)
      if [ "$(silky_power_source)" = "Battery Power" ]; then echo "-b"; else echo "-c"; fi
      ;;
    battery)
      silky_has_battery || silky_die "This Mac has no battery."
      echo "-b"
      ;;
    ac) echo "-c" ;;
    all)
      if silky_has_battery; then echo "-b"; fi
      echo "-c"
      ;;
    *) silky_die "--source must be current, battery, ac or all" ;;
  esac
}

silky_scope_label() {
  if [ "$1" = "-b" ]; then echo "on battery"; else echo "on power adapter"; fi
}

# Megabytes for a GPU limit, always leaving macOS at least 4 GB.
silky_compute_vram_mb() {
  _ram_mb="$(silky_ram_mb)"
  _pct="$1"
  if [ "$_pct" -lt 50 ]; then _pct=50; fi
  if [ "$_pct" -gt 90 ]; then _pct=90; fi
  _mb=$((_ram_mb * _pct / 100))
  if [ "$_mb" -gt $((_ram_mb - 4096)) ]; then _mb=$((_ram_mb - 4096)); fi
  if [ "$_mb" -lt $((_ram_mb / 2)) ]; then _mb=$((_ram_mb / 2)); fi
  echo "$_mb"
}

silky_plan_gpu_percent() {
  silky_is_number "$1" || silky_die "The GPU memory limit must be a whole number from 50 to 90, not '$1'."
  _mb="$(silky_compute_vram_mb "$1")"
  silky_info "GPU memory limit: ${_mb} MB of $(silky_ram_mb) MB (until restart)."
  silky_plan_gpu_limit "$_mb"
}

silky_apply_mode() {
  _mode="$1"
  shift
  _src="current"
  _plugged="performance"
  _vram=""
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) SILKY_DRY_RUN=1 ;;
      --no-vram) ;; # Default since 1.1; accepted for existing scripts.
      --vram-pct|--source|--plugged)
        [ "$#" -ge 2 ] || silky_die "$1 needs a value"
        case "$1" in
          --vram-pct) _vram="$2" ;;
          --source) _src="$2" ;;
          --plugged) _plugged="$2" ;;
        esac
        shift
        ;;
      --vram-pct=*) _vram="${1#*=}" ;;
      --source=*) _src="${1#*=}" ;;
      --plugged=*) _plugged="${1#*=}" ;;
      *) silky_die "Unknown flag for silky mode: $1" ;;
    esac
    shift
  done
  case "$_plugged" in
    battery|balanced|performance) ;;
    *) silky_die "--plugged must be battery, balanced or performance" ;;
  esac

  silky_load_power
  SILKY_PLAN=""
  if [ "$_mode" = "auto" ]; then
    if silky_has_battery; then
      silky_info "Battery mode on battery, $_plugged mode on power adapter."
      silky_plan_mode battery -b
    else
      silky_info "This Mac has no battery; using $_plugged mode."
    fi
    silky_plan_mode "$_plugged" -c
  else
    _scopes="$(silky_scopes "$_src")" || exit 1
    for _s in $_scopes; do
      silky_info "Applying $_mode mode $(silky_scope_label "$_s")."
      silky_plan_mode "$_mode" "$_s"
    done
  fi
  if [ "$_mode" = "performance" ] || [ "$_plugged" = "performance" ]; then
    if [ "$_mode" != "battery" ] && [ "$_mode" != "balanced" ] && ! silky_supports_high_power; then
      silky_info "High Power Mode is not supported on this Mac, so Performance uses Automatic (powermode 0)."
    fi
  fi
  if [ -n "$_vram" ]; then
    silky_plan_gpu_percent "$_vram"
  fi
  silky_commit_plan
}

silky_gpu() {
  _want="${1:-}"
  [ -n "$_want" ] || silky_die "Usage: silky gpu <50-90|default> [--dry-run]"
  if [ "${2:-}" = "--dry-run" ]; then SILKY_DRY_RUN=1; fi
  silky_load_power
  SILKY_PLAN=""
  if [ "$_want" = "default" ]; then
    silky_info "GPU memory limit: macOS default."
    silky_plan_gpu_limit 0
  else
    silky_plan_gpu_percent "$_want"
  fi
  silky_commit_plan
}

# Put power settings back to how they were before Silky, or to Apple's
# defaults when no saved copy exists.
silky_reset() {
  if [ "${1:-}" = "--dry-run" ]; then SILKY_DRY_RUN=1; fi
  silky_load_power
  SILKY_PLAN=""
  _saved="${SILKY_SUPPORT_DIR}/original-power.txt"
  if [ -s "$_saved" ]; then
    silky_info "Restoring the power settings from before Silky's first change."
    _live="$SILKY_PM_CUSTOM"
    for _s in $(silky_scopes all); do
      if [ "$_s" = "-b" ]; then _section="Battery Power"; else _section="AC Power"; fi
      for _k in powermode lowpowermode powernap lessbright sleep womp; do
        SILKY_PM_CUSTOM="$(cat "$_saved")"
        _v="$(silky_profile_value "$_section" "$_k")"
        SILKY_PM_CUSTOM="$_live"
        if silky_is_number "$_v"; then
          silky_plan_pmset "$_s" "$_k" "$_v"
        fi
      done
    done
  else
    silky_info "Restoring Apple's default power settings."
    for _s in $(silky_scopes all); do
      silky_plan_mode balanced "$_s"
    done
  fi
  if [ "$(silky_gpu_wired_limit)" != "unsupported" ]; then
    silky_plan_gpu_limit 0
  fi
  silky_commit_plan
}
