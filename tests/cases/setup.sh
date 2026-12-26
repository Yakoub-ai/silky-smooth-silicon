. "$(dirname "$0")/../lib.sh"
VERSION="$(sed -n 's/^SILKY_VERSION="\(.*\)"/\1/p' "$ROOT/cli/lib/common.sh")"

# --- Password-free rule ---
setup_fixture macbook-pro-max
me="$(id -un)"
F="$SILKY_SUDOERS_DIR/silky-smooth-silicon"
out="$(silky permissions install --dry-run)"
assert_contains "real visudo accepts the rule" "$out" "accepted"
check_not "dry run installs nothing" test -e "$F"
assert_not_contains "the rule has no wildcard" "$out" "*"
for bad in 'x ALL=(ALL) NOPASSWD: ALL #' '' root ALL '-x' 'no-such-user-here'; do
  check_not "refuses user name [$bad]" silky permissions install --user "$bad"
done
clear_log
silky permissions install </dev/null >/dev/null; assert_eq "installs with sudo when it needs no password" 0 "$?"
check "that installs the rule" test -f "$F"
assert_not_contains "and opens no prompt, which could wait forever" "$(log)" "osascript"
rm -f "$F"; clear_log
SILKY_MOCK_SUDO_OK=0 silky permissions install </dev/null >/dev/null; assert_eq "otherwise installs through an admin prompt" 0 "$?"
assert_eq "one admin prompt" 1 "$(log | grep -c '^osascript')"
check "rule file exists" test -f "$F"
assert_eq "rule file is read-only" 440 "$(stat -f %Lp "$F")"
assert_contains "the rule survives quoting" "$(cat "$F")" '^iogpu\.wired_limit_mb=[0-9]{1,7}$'
check "the installed file is valid" visudo -cf "$F"
assert_eq "no staging file is left" 1 "$(ls -A "$SILKY_SUDOERS_DIR" | wc -l | tr -d ' ')"
assert_eq "status is on" on "$(silky permissions status)"
silky permissions remove >/dev/null
assert_eq "status is off after removal" off "$(silky permissions status)"

# The rule's own patterns, checked with the commands Silky really sends.
re="$(silky permissions install --dry-run | sed -n 's/^Cmnd_Alias SILKY_PMSET = [^ ]* //p')"
for ok in "-b powermode 1" "-c sleep 0" "-b lessbright 1"; do check "rule allows pmset $ok" grep -Eq -- "$re" <<<"$ok"; done
for no in "-a powermode 1" "-b hibernatemode 0" "schedule wake 1" "-b sleep 1 womp 1" "sleepnow"; do
  check_not "rule refuses pmset $no" grep -Eq -- "$re" <<<"$no"
done
re="$(silky permissions install --dry-run | sed -n 's/^Cmnd_Alias SILKY_GPU = [^ ]* //p')"
check "rule allows the GPU limit" grep -Eq -- "$re" <<<"iogpu.wired_limit_mb=4096"
check_not "rule refuses extra sysctl settings" grep -Eq -- "$re" <<<"iogpu.wired_limit_mb=1 kern.maxproc=9"

# --- Installer, command only ---
P="$WORKDIR/prefix"
/bin/bash "$ROOT/scripts/install.sh" --cli-only --prefix "$P" >/dev/null 2>&1
assert_eq "command works through the link" "$VERSION" "$("$P/silky" version)"
rm "$P/silky"
/bin/bash "$ROOT/scripts/install.sh" --cli-only --copy --prefix "$P" >/dev/null 2>&1
check_not "--copy makes a real file" test -L "$P/silky"
assert_eq "copied command finds its libraries" "$VERSION" "$("$P/silky" version)"
check "installer --check runs" /bin/bash "$ROOT/scripts/install.sh" --check
check_not "installer rejects unknown flags" /bin/bash "$ROOT/scripts/install.sh" --nope

# --- App install, using a stand-in app bundle ---
APP="Silky Smooth Silicon.app"
fake() {
  rm -rf "$WORKDIR/dist"
  mkdir -p "$WORKDIR/dist/$APP/Contents/MacOS" "$WORKDIR/dist/$APP/Contents/Resources"
  cp "$ROOT/app/Resources/Info.plist" "$WORKDIR/dist/$APP/Contents/"
  cp -R "$ROOT/cli" "$WORKDIR/dist/$APP/Contents/Resources/cli"
  printf '#!/bin/sh\necho "$@" >>"%s/app.log"\n# %s\n' "$WORKDIR" "$1" >"$WORKDIR/dist/$APP/Contents/MacOS/SilkySmoothSilicon"
  chmod +x "$WORKDIR/dist/$APP/Contents/MacOS/SilkySmoothSilicon"
  codesign --force --deep --sign - "$WORKDIR/dist/$APP" 2>/dev/null
}
inst() { /bin/bash "$ROOT/scripts/install.sh" --from "$WORKDIR/dist/$APP" --app-dir "$WORKDIR/apps" --no-launch --yes "$@"; }
fake one
out="$(inst --dry-run 2>&1)"; check_not "dry run installs no app" test -e "$WORKDIR/apps/$APP"
out="$(inst 2>&1)"; assert_eq "app install succeeds" 0 "$?"
check "app is in place" test -x "$WORKDIR/apps/$APP/Contents/MacOS/SilkySmoothSilicon"
assert_eq "command links into the app" "$VERSION" "$("$HOME/.local/bin/silky" version)"
fake two
inst >/dev/null 2>&1
check "reinstall updates the app" grep -q two "$WORKDIR/apps/$APP/Contents/MacOS/SilkySmoothSilicon"
fake three; echo tampered >>"$WORKDIR/dist/$APP/Contents/Resources/cli/silky"
check_not "a damaged app is refused" inst
check "the working app survives a failed update" grep -q two "$WORKDIR/apps/$APP/Contents/MacOS/SilkySmoothSilicon"
assert_eq "no staging folders are left" "$APP" "$(ls -A "$WORKDIR/apps")"

# --- One-command install, downloading from a folder instead of GitHub ---
rm -rf "$WORKDIR/apps/$APP" "$HOME/.local/bin/silky"
fake four
mkdir "$WORKDIR/dist/$APP/Contents/Resources/scripts" "$WORKDIR/web"
cp "$ROOT/scripts/install.sh" "$WORKDIR/dist/$APP/Contents/Resources/scripts/"
codesign --force --deep --sign - "$WORKDIR/dist/$APP" 2>/dev/null
Z="Silky-Smooth-Silicon.zip"
web() { # piped into bash, as in the README
  SILKY_DOWNLOAD_URL="file://$WORKDIR/web" TMPDIR="$WORKDIR/web-tmp" /bin/bash -s -- --app-dir "$WORKDIR/apps" --yes "$@" <"$ROOT/install.sh"
}
mkdir "$WORKDIR/web-tmp"
check_not "a failed download stops the install" web
ditto -c -k --keepParent "$WORKDIR/dist/$APP" "$WORKDIR/web/$Z"
echo "0000000000000000000000000000000000000000000000000000000000000000  $Z" >"$WORKDIR/web/$Z.sha256"
check_not "a wrong checksum stops the install" web
check_not "neither installed anything" test -e "$WORKDIR/apps/$APP"
(cd "$WORKDIR/web" && shasum -a 256 "$Z" >"$Z.sha256")
web --cli-only --prefix "$WORKDIR/web-prefix" >/dev/null 2>&1
assert_eq "one-command --cli-only outlives the download" "$VERSION" "$("$WORKDIR/web-prefix/silky" version)"
clear_log
out="$(web 2>&1)"; assert_eq "one-command install succeeds" 0 "$?"
check "the downloaded app is in place" grep -q four "$WORKDIR/apps/$APP/Contents/MacOS/SilkySmoothSilicon"
assert_eq "its command works" "$VERSION" "$("$HOME/.local/bin/silky" version)"
assert_contains "it starts the installed app" "$(log)" "$WORKDIR/apps/$APP"
assert_eq "the download is removed" "" "$(ls -A "$WORKDIR/web-tmp")"

# --- Update ---
INSTALLED="$WORKDIR/apps/$APP/Contents/Resources/cli/silky"
up() { SILKY_DOWNLOAD_URL="file://$WORKDIR/web" /bin/bash "$INSTALLED" update "$@"; }
check_not "no connection is an error" up --check
for v in "<html>" "" "1.0; rm"; do echo "$v" >"$WORKDIR/web/version.txt"; check_not "refuses version [$v]" up --check; done
echo "$VERSION" >"$WORKDIR/web/version.txt"; assert_contains "same version" "$(up --check)" "current"
echo 1.0.9 >"$WORKDIR/web/version.txt"; assert_contains "older version" "$(up --check)" "current"
echo 1.10.0 >"$WORKDIR/web/version.txt"; assert_eq "1.10 is newer than 1.9" "available	1.10.0" "$(up --check)"
fake five; cp "$ROOT/install.sh" "$WORKDIR/dist/$APP/Contents/Resources/"
mkdir -p "$WORKDIR/dist/$APP/Contents/Resources/scripts"; cp "$ROOT/scripts/install.sh" "$WORKDIR/dist/$APP/Contents/Resources/scripts/"
codesign --force --deep --sign - "$WORKDIR/dist/$APP" 2>/dev/null
cp "$ROOT/install.sh" "$WORKDIR/apps/$APP/Contents/Resources/"
rm "$WORKDIR/web/$Z"; ditto -c -k --keepParent "$WORKDIR/dist/$APP" "$WORKDIR/web/$Z"
check_not "a wrong checksum stops the update" up
check "and keeps the old version" grep -q four "$WORKDIR/apps/$APP/Contents/MacOS/SilkySmoothSilicon"
(cd "$WORKDIR/web" && shasum -a 256 "$Z" >"$Z.sha256")
up >/dev/null 2>&1; assert_eq "update succeeds" 0 "$?"
check "the new version is in place" grep -q five "$WORKDIR/apps/$APP/Contents/MacOS/SilkySmoothSilicon"
check_not "a copy outside the app can't update itself" env SILKY_DOWNLOAD_URL="file://$WORKDIR/web" /bin/bash "$SILKY" update

# --- Uninstall ---
silky permissions install >/dev/null
silky mode performance >/dev/null
silky uninstall --dry-run >/dev/null
check "uninstall dry run keeps the app" test -d "$WORKDIR/apps/$APP"
check_not "uninstall needs confirmation" sh -c "/bin/bash '$SILKY' uninstall </dev/null"
echo '#!/bin/sh' >"$HOME/keep"
"$HOME/.local/bin/silky" uninstall --yes >/dev/null; assert_eq "uninstall succeeds from inside the app" 0 "$?"
check_not "app removed" test -e "$WORKDIR/apps/$APP"
check_not "command removed" test -L "$HOME/.local/bin/silky"
check_not "rule removed" test -e "$F"
check_not "saved settings removed" test -e "$HOME/Library/Application Support/Silky Smooth Silicon"
assert_eq "power settings restored" 0 "$(state AC_POWERMODE)"
assert_contains "login item removed" "$(cat "$WORKDIR/app.log")" "--unregister-login-item"
mkdir -p "$HOME/.local/bin"; printf '#!/bin/sh\necho other\n' >"$HOME/.local/bin/silky"
silky uninstall --yes >/dev/null 2>&1
check "another tool named silky is left alone" test -f "$HOME/.local/bin/silky"
teardown_fixture
finish
