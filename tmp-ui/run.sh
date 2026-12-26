set -u
out="$RUNNER_TEMP/ui"; mkdir -p "$out"; n=10
P=SilkySmoothSilicon
swiftc -swift-version 5 tmp-ui/ui.swift -o "$RUNNER_TEMP/uitool" || exit 1
U="$RUNNER_TEMP/uitool"
shot() { n=$((n+1)); screencapture -x "$out/$n-$1.png"; "$U" dump $P > "$out/$n-$1.txt" 2>&1; echo "== $n-$1"; }
press() { "$U" press $P "$@"; }
side() { "$U" side $P "$1"; }
allow() { for p in UserNotificationCenter "User Notification Center" universalAccessAuthWarn; do "$U" press "$p" Allow; "$U" press "$p" OK; done; }
T="/Applications/Silky Test.app"; L=~/Library/Caches/com.example.silkytest
mkdir -p ~/Movies "$T/Contents" "$L" ~/Library/Caches/pip
mkfile 600m ~/Movies/big-test.mov; dd if=/dev/zero of=$HOME/Library/Caches/pip/blob bs=1m count=50 2>/dev/null; echo x > "$L/x"
plutil -create xml1 "$T/Contents/Info.plist"; plutil -insert CFBundleIdentifier -string com.example.silkytest "$T/Contents/Info.plist"
echo "windows owned by:"; "$U" dump $P | head -1
side "Clean Up"; sleep 12; shot clean
press "Look for Files"; sleep 4; shot permission; allow; sleep 3; allow; sleep 3; allow; sleep 15; shot files
press "Clean *" last; sleep 2; shot clean-confirm; press "Clean"; sleep 12; shot cleaned
ls ~/Library/Caches/pip/blob ~/Movies/big-test.mov
side "Memory"; sleep 7; shot memory
side "Uninstall Apps"; sleep 10; shot apps
press "Uninstall Silky Test"; sleep 5; shot uninstall-confirm; press "Move to Trash"; sleep 7; shot uninstalled
ls -d "$T" "$L"
side "Tune-Up"; sleep 6; shot tuneup
side "Report"; sleep 8; shot report
side "Settings"; sleep 4; shot settings; press "Check Now"; sleep 5; shot update-check
side "Get Started"; sleep 2; press "Turn On"; sleep 4; shot login; press "Turn On" last; sleep 4; shot alerts
pgrep -x $P >/dev/null && echo "still running"; ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i silky || echo "no crash reports"
