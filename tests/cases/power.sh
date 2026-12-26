. "$(dirname "$0")/../lib.sh"

# --- MacBook Air on battery, no High Power Mode ---
setup_fixture macbook-air
silky mode performance --source ac >/dev/null
assert_not_contains "air never gets powermode writes" "$(writes)" " powermode "
clear_log
silky mode battery >/dev/null
assert_contains "air battery uses lowpowermode" "$(writes)" "pmset -b lowpowermode 1"
assert_eq "air battery turns Power Nap off" 0 "$(state BATTERY_POWERNAP)"
assert_eq "air battery dims the display" 1 "$(state BATTERY_LESSBRIGHT)"
assert_not_contains "modes only touch the current source" "$(writes)" "pmset -c"
clear_log
out="$(silky mode battery)"
assert_eq "repeating a mode writes nothing" "" "$(writes)"
assert_contains "repeating a mode says so" "$out" "Nothing to change"
silky mode performance >/dev/null
assert_eq "performance on battery keeps sleep on" 1 "$(state BATTERY_SLEEP)"
assert_contains "air status says High Power is unsupported" "$(silky status)" "not supported"
teardown_fixture

# --- MacBook Pro, plugged in, High Power Mode ---
setup_fixture macbook-pro-max
silky mode performance >/dev/null
assert_eq "pro performance is High Power" 2 "$(state AC_POWERMODE)"
assert_eq "pro performance stays awake on adapter" 0 "$(state AC_SLEEP)"
assert_eq "performance leaves the GPU limit alone" 0 "$(state GPU_WIRED_LIMIT_MB)"
silky mode balanced >/dev/null
assert_eq "balanced is Automatic" 0 "$(state AC_POWERMODE)"
assert_eq "balanced sleeps again" 1 "$(state AC_SLEEP)"
silky mode auto >/dev/null
assert_eq "auto: Low Power on battery" 1 "$(state BATTERY_POWERMODE)"
assert_eq "auto: High Power on adapter" 2 "$(state AC_POWERMODE)"
clear_log
silky mode auto >/dev/null
assert_eq "auto again needs no privileges" "" "$(writes)"
silky mode auto --plugged balanced >/dev/null
assert_eq "auto honours --plugged" 0 "$(state AC_POWERMODE)"
silky mode performance --source all >/dev/null
assert_eq "--source all covers battery" 2 "$(state BATTERY_POWERMODE)"
set_state POWER_SOURCE '"Battery Power"'
set_state AC_POWERMODE 0
silky mode performance --source ac >/dev/null
assert_eq "High Power is still detected while on battery" 2 "$(state AC_POWERMODE)"

clear_log
silky mode battery --source all --dry-run >/dev/null
silky gpu 80 --dry-run >/dev/null
silky reset --dry-run >/dev/null
assert_eq "dry runs write nothing" "" "$(writes)"
check_not "unknown mode fails" silky mode turbo
check_not "unknown flag fails" silky mode battery --nope
check_not "bad source fails" silky mode battery --source moon
check_not "missing flag value fails" silky mode battery --source

# --- GPU limit ---
silky gpu 75 >/dev/null
assert_eq "75% of 64 GB" 49152 "$(state GPU_WIRED_LIMIT_MB)"
silky mode battery >/dev/null
assert_eq "modes keep a chosen GPU limit" 49152 "$(state GPU_WIRED_LIMIT_MB)"
silky gpu default >/dev/null
assert_eq "gpu default" 0 "$(state GPU_WIRED_LIMIT_MB)"
silky mode performance --vram-pct 80 >/dev/null
assert_eq "--vram-pct 80" 52428 "$(state GPU_WIRED_LIMIT_MB)"
for bad in abc -5 7.5 "" 99999999999; do
  clear_log
  check_not "gpu rejects [$bad]" silky gpu "$bad"
  assert_eq "gpu [$bad] writes nothing" "" "$(writes)"
done
set_state MEMSIZE_BYTES 8589934592
silky gpu 90 >/dev/null
assert_eq "8 GB Mac keeps 4 GB for macOS" 4096 "$(state GPU_WIRED_LIMIT_MB)"
teardown_fixture

# --- Reset restores the originals ---
setup_fixture macbook-air
before="$(grep -E 'BATTERY_(LOW|SLEEP|LESS)|AC_(LOW|SLEEP|WOMP)|POWERNAP' "$WORKDIR/state.env" | sort)"
silky mode battery --source all >/dev/null
silky mode performance --source all >/dev/null
silky gpu 75 >/dev/null
silky reset >/dev/null
assert_eq "reset restores the original settings" "$before" "$(grep -E 'BATTERY_(LOW|SLEEP|LESS)|AC_(LOW|SLEEP|WOMP)|POWERNAP' "$WORKDIR/state.env" | sort)"
assert_eq "reset clears the GPU limit" 0 "$(state GPU_WIRED_LIMIT_MB)"
teardown_fixture

# --- Desktop Mac ---
setup_fixture mac-mini
out="$(silky mode auto)"; assert_eq "mini auto works" 0 "$?"
silky mode battery >/dev/null; assert_eq "mini low power works" 1 "$(state AC_LOWPOWERMODE)"
silky mode balanced --source all >/dev/null
assert_not_contains "mini never gets battery writes" "$(log)" "pmset -b"
check_not "mini rejects --source battery" silky mode battery --source battery
assert_contains "mini status" "$(silky status)" "No battery"
set_state AC_LOWPOWERMODE ""
assert_contains "a missing Low Power setting is named" "$(silky status)" "lowpowermode unavailable"
set_state AC_LOWPOWERMODE 0
teardown_fixture

# --- One prompt at most ---
setup_fixture macbook-pro-max
export SILKY_MOCK_SUDO_OK=0
silky mode auto >/dev/null
assert_eq "several changes share one admin prompt" 1 "$(grep -c '^osascript -e' "$WORKDIR/cmd.log")"
assert_eq "the prompt applied the changes" 2 "$(state AC_POWERMODE)"
export SILKY_MOCK_OSASCRIPT_OK=0
out="$(silky mode battery 2>&1)"; rc=$?
assert_eq "cancelling has its own exit code" 77 "$rc"
assert_contains "cancelling is explained" "$out" "Cancelled"
assert_eq "cancelling changes nothing" 2 "$(state AC_POWERMODE)"
teardown_fixture
finish
