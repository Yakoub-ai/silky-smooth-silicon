#!/usr/bin/env bash
# Flag-driven optimizer. Destructive or privileged work is opt-in.

silky_optimize_guidance() {
  printf '\n== Settings only you can change ==\n'
  printf 'Spotlight Privacy:\n'
  printf '  open "x-apple.systempreferences:com.apple.Spotlight-Settings.extension?privacy"\n'
  printf '  Add your project folders. silky spotlight shows which ones are still indexed.\n'
  printf 'Reduce Transparency / Liquid Glass Tinted:\n'
  printf '  open "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Display"\n'
  printf 'Apple Intelligence:\n'
  printf '  open "x-apple.systempreferences:com.apple.Siri-Settings.extension"\n'
  printf 'Login Items:\n'
  printf '  open "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"\n'
}

silky_optimize_power() {
  printf '\n== Power profiles ==\n'
  silky_apply_mode auto --plugged performance
}

silky_optimize_claude() {
  printf '\n== Claude cleanupPeriodDays ==\n'
  case "$(silky_claude_cleanup_days)" in
    [1-7]) silky_info "Already 7 days or fewer."; return 0 ;;
  esac
  printf 'Claude Code will permanently delete chat history older than 7 days.\n'
  silky_json_set_cleanup_days "${HOME}/.claude/settings.json" 7 || return 1
  if ! silky_is_dry_run; then
    printf 'Set cleanupPeriodDays to 7 in %s\n' "${HOME}/.claude/settings.json"
  fi
}

silky_optimize_simulators() {
  printf '\n== iOS Simulators ==\n'
  if ! silky_have_simctl; then
    printf 'Xcode simulators are not installed; nothing to do.\n'
    return 0
  fi
  if silky_is_dry_run; then
    printf 'DRY   xcrun simctl shutdown booted\n'
    return 0
  fi
  xcrun simctl shutdown booted >/dev/null 2>&1 || true
  printf 'Requested shutdown of booted iOS Simulators.\n'
}

# Automation browsers (Playwright, Puppeteer) whose parent process is gone.
# Only the main process of each browser is listed; its helpers exit with it.
silky_headless_pids() {
  ps -xo pid=,ppid=,etime=,args= 2>/dev/null | awk '
    $2 != 1 { next }
    $3 !~ /-|:.*:/ { split($3, t, ":"); if (t[1] + 0 < 5) next }
    / --type=/ { next }
    /chrome-headless-shell|--headless|ms-playwright|\.cache\/puppeteer/ { print $1 }'
}

silky_optimize_headless() {
  printf '\n== Abandoned headless browsers ==\n'
  _pids="$(silky_headless_pids)"
  if [ -z "$_pids" ]; then
    printf 'None running.\n'
    return 0
  fi
  for _pid in $_pids; do
    if silky_is_dry_run; then
      printf 'DRY   kill %s\n' "$_pid"
    elif kill "$_pid" 2>/dev/null; then
      printf 'Stopped %s\n' "$_pid"
    fi
  done
}

silky_optimize_derived_data() {
  printf '\n== Stale DerivedData (>3h) ==\n'
  if silky_running Xcode; then
    printf 'Quit Xcode first; its build data is in use.\n'
    return 0
  fi
  _root="${HOME}/Library/Developer/Xcode/DerivedData"
  if [ ! -d "$_root" ]; then
    printf 'DerivedData is absent; nothing to clean.\n'
    return 0
  fi

  # macOS find supports -mmin; GNU find does too.
  find "$_root" -mindepth 1 -maxdepth 1 -mmin +180 2>/dev/null | while IFS= read -r _item; do
    if silky_is_dry_run; then
      printf 'DRY   rm -rf %s\n' "$_item"
    else
      rm -rf "$_item"
      printf 'Removed stale %s\n' "$_item"
    fi
  done
}

silky_optimize_usage() {
  cat <<'EOF'
Usage: silky optimize [--dry-run] [--power] [--claude-cleanup] [--simulators] [--headless] [--derived-data]

Safe, flag-driven optimizer. With no action flags, prints guidance only.

  --dry-run          Print actions without changing anything
  --power            Apply recommended Battery + AC pmset profiles
  --claude-cleanup   Set ~/.claude/settings.json cleanupPeriodDays to 7
                     (deletes Claude Code chat history older than 7 days)
  --simulators       Shut down booted iOS Simulators
  --headless         Stop automation browsers left behind by a finished script
  --derived-data     Remove DerivedData entries older than 3 hours
EOF
}

silky_optimize() {
  _power=0
  _claude=0
  _sims=0
  _headless=0
  _derived=0
  _any=0
  _status=0

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run)
        SILKY_DRY_RUN=1
        export SILKY_DRY_RUN
        ;;
      --power) _power=1; _any=1 ;;
      --claude-cleanup) _claude=1; _any=1 ;;
      --simulators) _sims=1; _any=1 ;;
      --headless) _headless=1; _any=1 ;;
      --derived-data) _derived=1; _any=1 ;;
      -h|--help)
        silky_optimize_usage
        return 0
        ;;
      *)
        silky_die "Unknown flag for silky optimize: $1"
        ;;
    esac
    shift
  done

  printf 'Silky Smooth Silicon optimize\n'
  if [ "$_any" = "0" ]; then
    printf 'No action flags given. Re-run with --power, --claude-cleanup, --simulators, and/or --derived-data.\n'
    silky_optimize_guidance
    return 0
  fi

  if [ "$_power" = "1" ]; then silky_optimize_power || _status=1; fi
  if [ "$_claude" = "1" ]; then silky_optimize_claude || _status=1; fi
  if [ "$_sims" = "1" ]; then silky_optimize_simulators || _status=1; fi
  if [ "$_headless" = "1" ]; then silky_optimize_headless || _status=1; fi
  if [ "$_derived" = "1" ]; then silky_optimize_derived_data || _status=1; fi
  silky_optimize_guidance
  return "$_status"
}
