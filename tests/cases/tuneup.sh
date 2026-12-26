. "$(dirname "$0")/../lib.sh"
setup_fixture macbook-air
S="$HOME/.claude/settings.json"

# --- Claude settings ---
printf '{"zeta":1,"name":"Zoë","alpha":{"b":[1,2]}}\n' >"$S"; chmod 600 "$S"
silky optimize --claude-cleanup --dry-run >/dev/null
assert_not_contains "dry run leaves settings alone" "$(cat "$S")" cleanup
silky optimize --claude-cleanup >/dev/null
assert_contains "sets 7 days" "$(cat "$S")" '"cleanupPeriodDays": 7'
assert_contains "keeps non-English text" "$(cat "$S")" 'Zoë'
assert_eq "keeps key order" "zeta name alpha cleanupPeriodDays" "$(grep -oE '^  "[a-zA-Z]+"' "$S" | tr -d ' "' | tr '\n' ' ' | sed 's/ $//')"
assert_eq "keeps permissions" 600 "$(stat -f %Lp "$S")"
printf '{"cleanupPeriodDays": 3}' >"$S"
silky optimize --claude-cleanup >/dev/null
assert_contains "never raises a shorter period" "$(cat "$S")" ': 3'
printf '{"broken": ' >"$S"
check_not "malformed settings fail" silky optimize --claude-cleanup
assert_eq "malformed settings are untouched" '{"broken": ' "$(cat "$S")"
mkdir "$HOME/dotfiles"; echo '{"a":1}' >"$HOME/dotfiles/s.json"; rm "$S"; ln -s ../dotfiles/s.json "$S"
silky optimize --claude-cleanup >/dev/null
check "a symlinked settings file stays a symlink" test -L "$S"
assert_contains "and its target is updated" "$(cat "$HOME/dotfiles/s.json")" '"cleanupPeriodDays": 7'
rm "$S"; silky optimize --claude-cleanup >/dev/null
assert_contains "a missing file is created" "$(cat "$S")" '"cleanupPeriodDays": 7'

# --- Simulators, headless browsers, DerivedData ---
clear_log
silky optimize --simulators >/dev/null
assert_contains "shuts down simulators" "$(log)" "simctl shutdown booted"
clear_log
SILKY_MOCK_DEVTOOLS=0 silky optimize --simulators >/dev/null
assert_not_contains "no developer tools: xcrun is never called" "$(log)" "xcrun"
assert_eq "only old, orphaned main browsers are stopped" "DRY   kill 501" "$(silky optimize --headless --dry-run | grep kill)"
D="$HOME/Library/Developer/Xcode/DerivedData"
mkdir -p "$D/Old" "$D/New"; touch -t 202001010000 "$D/Old"
SILKY_MOCK_RUNNING=Xcode silky optimize --derived-data >/dev/null
check "Xcode open keeps DerivedData" test -d "$D/Old"
silky optimize --derived-data >/dev/null
check_not "old DerivedData removed" test -d "$D/Old"
check "recent DerivedData kept" test -d "$D/New"
check_not "unknown optimize flag fails" silky optimize --everything

# --- Audit ---
clear_log
mkdir -p "$HOME/Documents/demo/.git"
out="$(SILKY_MOCK_ICLOUD_SYNC=1 silky audit 2>&1)"; rc=$?
assert_eq "audit succeeds" 0 "$rc"
assert_eq "audit writes nothing" "" "$(writes)"
assert_contains "audit warns when less than 60 GB is free" "$out" "Keep 60 GB or more free"
assert_contains "audit uses the same storage wording as Tune-Up" "$out" "so macOS has room when memory fills up"
assert_not_contains "audit does not use swap-floor jargon" "$out" "swap floor"
assert_not_contains "audit does not use LLM jargon" "$out" "LLM"
assert_not_contains "audit does not say bloat and zombie" "$out" "Bloat and zombie"
assert_not_contains "audit does not print raw accessibility flags" "$out" "reduceTransparency="
assert_contains "audit finds repos in iCloud" "$out" "$HOME/Documents/demo"
assert_contains "audit counts simulators" "$out" "1 iOS Simulator"
set_state SSD_FREE_GB 95
assert_contains "plenty of free space is reported as enough" "$(silky audit)" "OK    95 GB is free"
assert_not_contains "plenty of free space is not flagged" "$(silky audit)" "WARN  95 GB is free"
set_state SSD_TOTAL_GB 14; set_state SSD_FREE_GB 12
assert_contains "a small disk that is mostly free is not flagged" "$(silky audit)" "OK    12 GB is free on this 14 GB disk"
assert_not_contains "a small disk that is mostly free does not use the 60 GB warning" "$(silky audit)" "Keep 60 GB or more free"
set_state SSD_TOTAL_GB 14; set_state SSD_FREE_GB 2
assert_contains "a small disk that is nearly full is flagged" "$(silky audit)" "Keep plenty of free space"
set_state MEMORY_FREE_PCT 5; echo MEMORY_PRESSURE=4 >>"$WORKDIR/state.env"
assert_contains "audit reports real memory pressure" "$(silky audit)" "WARN  Memory pressure is critical"
SILKY_MOCK_DEVTOOLS=0 silky audit >/dev/null 2>&1
assert_eq "audit works without developer tools" 0 "$?"
caps="$(silky capabilities)"
assert_contains "capabilities for the app" "$caps" "high_power	0"
teardown_fixture
finish
