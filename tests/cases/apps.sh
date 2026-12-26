. "$(dirname "$0")/../lib.sh"
setup_fixture macbook-air
A="$SILKY_APPS_DIR"
L="$HOME/Library"
app() { # app <path> <identifier>
  mkdir -p "$1/Contents/MacOS"
  dd if=/dev/zero of="$1/Contents/MacOS/main" bs=1m count=1 2>/dev/null
  plutil -create xml1 "$1/Contents/Info.plist"
  plutil -insert CFBundleIdentifier -string "$2" "$1/Contents/Info.plist"
}
app "$A/Paint Pro's.app" com.example.paint
app "$A/Notes.app" com.example.notes
app "$A/Safari.app" com.apple.Safari
app "$A/Suite/Tool.app" com.example.tool
app "$A/Odd.app" '../../Documents'
app "$A/Silky Smooth Silicon.app" dev.silkysilicon.SilkySmoothSilicon
mkdir -p "$L/Application Support/com.example.paint" "$L/Application Support/Paint Pro's" "$L/Application Support/com.example.paint2" \
  "$L/Caches/com.example.paint" "$L/Preferences" "$HOME/Documents/keep"
touch "$L/Preferences/com.example.paint.plist" "$L/Preferences/com.example.notes.plist"
ln -s "$HOME/Documents" "$L/Caches/Paint Pro's"

export SILKY_MOCK_OPENED="$A/Notes.app|2026-01-05 10:00:00 +0000"
rows="$(silky apps --tsv)"
assert_eq "lists added apps, also in folders" 4 "$(printf '%s\n' "$rows" | grep -c .)"
assert_not_contains "not Apple's" "$rows" "Safari"
assert_not_contains "not Silky" "$rows" "Silky Smooth"
assert_contains "says when it was opened" "$rows" "Last opened 2026-01-05."
check "human list works" silky apps

P="$A/Paint Pro's.app"
plan="$(silky apps remove "$P" --dry-run)"
assert_eq "finds exactly this app's files" 5 "$(printf '%s\n' "$plan" | grep -c '^would-remove')"
check "dry run removes nothing" test -d "$P"
export SILKY_MOCK_OPEN_APP="$P/Contents/MacOS/main"
assert_contains "an open app is refused" "$(silky apps remove "$P" 2>&1)" "Quit Paint Pro's first"
export SILKY_MOCK_OPEN_APP=""
for bad in "$A/Safari.app" "$A/Silky Smooth Silicon.app" "$A" "$HOME/Documents" "/System/Applications/Mail.app" ""; do
  check_not "refuses [$bad]" silky apps remove "$bad"
done
check_not "remove needs confirmation" sh -c "/bin/bash '$SILKY' apps remove '$P' </dev/null"
check "remove without confirmation keeps the app" test -d "$P"
silky apps remove "$P" --yes >/dev/null; assert_eq "removal succeeds" 0 "$?"
check_not "the app is gone" test -e "$P"
check "it is in the Trash" test -d "$HOME/.Trash/Paint Pro's.app"
check_not "so are its settings" test -e "$L/Preferences/com.example.paint.plist"
check "similar names stay" test -d "$L/Application Support/com.example.paint2"
check "other apps' settings stay" test -f "$L/Preferences/com.example.notes.plist"
check "links are not followed" test -d "$HOME/Documents/keep"
assert_eq "a strange identifier can't reach other folders" 1 "$(silky apps remove "$A/Odd.app" --dry-run | grep -c .)"

# Names that would point at a whole folder, or at macOS's own data.
app "$A/..app" com.example.dot; app "$A/...app" com.example.dots; app "$A/icloud.app" com.example.cloud
mkdir -p "$L/Application Support/iCloud"
assert_eq "apps with hidden names are not listed" 0 "$(silky apps --tsv | grep -c 'com.example.dot\|/\.\.*app')"
for bad in "$A/..app" "$A/...app"; do check_not "refuses ${bad##*/}" silky apps remove "$bad" --dry-run; done
assert_eq "macOS's own folders are never leftovers, in any case" 1 "$(silky apps remove "$A/icloud.app" --dry-run | grep -c .)"

# Most disks ignore case, so identifiers have to be compared that way too.
app "$A/Fake Mail.app" Com.Apple.mail; app "$A/Fake Silky.app" DEV.silkysilicon.SilkySmoothSilicon
mkdir -p "$L/Caches/com.apple.mail"
for bad in "Fake Mail" "Fake Silky"; do check_not "refuses $bad" silky apps remove "$A/$bad.app" --dry-run; done
app "$A/Twin.app" com.example.twin; app "$HOME/Applications/Twin 2.app" COM.example.Twin
touch "$L/Preferences/com.example.twin.plist"
assert_not_contains "copies are recognised in any case" "$(silky apps remove "$A/Twin.app" --dry-run)" "Preferences"

# With two copies, the settings still belong to the other one.
app "$HOME/Applications/Notes.app" com.example.notes
silky apps remove "$A/Notes.app" --yes >/dev/null
check "settings stay while another copy exists" test -f "$L/Preferences/com.example.notes.plist"

# An app that can't be moved keeps its settings.
chmod 500 "$HOME/Applications"
out="$(silky apps remove "$HOME/Applications/Notes.app" --yes)"; rc=$?
chmod 700 "$HOME/Applications"
assert_eq "failure is reported" "1 failed" "$rc $(printf '%s\n' "$out" | cut -f1)"
check "and its settings stay" test -f "$L/Preferences/com.example.notes.plist"
teardown_fixture
finish
