set -u
out="$RUNNER_TEMP/ui"; mkdir -p "$out"; n=10
P=SilkySmoothSilicon
shot() { n=$((n+1)); screencapture -x "$out/$n-$1.png"; echo "shot $n-$1"; }
press() { osascript tmp-ui/press.applescript "$P" "$1" 2>&1; }
pane() { osascript -e "tell application \"System Events\" to tell process \"$P\"
 set frontmost to true
 set p to position of window 1
 click at {(item 1 of p) + 70, (item 2 of p) + $1}
end tell" >/dev/null 2>&1 || echo "pane click failed"; }
# something to find
mkdir -p ~/Documents ~/Movies "/Applications/Silky Test.app/Contents" ~/Library/Caches/com.example.silkytest ~/Library/Caches/pip
mkfile 600m ~/Movies/big-test.mov; dd if=/dev/zero of=$HOME/Library/Caches/pip/blob bs=1m count=5 2>/dev/null
plutil -create xml1 "/Applications/Silky Test.app/Contents/Info.plist"; plutil -insert CFBundleIdentifier -string com.example.silkytest "/Applications/Silky Test.app/Contents/Info.plist"
osascript -e "tell application \"System Events\" to tell process \"$P\" to get {name, position, size} of windows"
pane 95; sleep 12; shot clean
press "Look for Files"; sleep 3; shot permission; sleep 15; shot files
press "Clean "; sleep 2; shot confirm; press "Clean"; sleep 1
pane 122; sleep 8; shot memory
pane 151; sleep 8; shot apps
press "Uninstall Silky Test"; sleep 4; shot uninstall-confirm; press "Move to Trash"; sleep 5; shot uninstalled
ls -d "/Applications/Silky Test.app" ~/Library/Caches/com.example.silkytest ~/Library/Caches/pip/blob ~/Movies/big-test.mov
pane 178; sleep 6; shot tuneup
pane 206; sleep 8; shot report
pane 234; sleep 4; shot settings; press "Check Now"; sleep 5; shot update-check
pane 66; sleep 2; osascript -e "tell application \"System Events\" to tell process \"$P\" to get name of every button of every group of window 1" 2>&1 | head -3
press "Turn On"; sleep 4; shot login-or-alerts
osascript -e "tell application \"System Events\" to tell process \"$P\" to click menu bar item 1 of menu bar 2" ; sleep 2; shot menu
pgrep -x $P && echo "still running"; ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i silky || echo "no crash reports"
