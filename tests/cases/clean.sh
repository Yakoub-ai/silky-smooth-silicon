. "$(dirname "$0")/../lib.sh"
setup_fixture macbook-pro-max
C="$HOME/Code"
fill() { mkdir -p "$1"; dd if=/dev/zero of="$1/blob" bs=1m count="${2:-2}" 2>/dev/null; }
age() { find "$1" -exec touch -h -t 202001010000 {} +; }
row() { printf '%s\n' "$scan" | awk -F '\t' -v p="$1" '$1 == p'; }
field() { row "$1" | cut -f"$2"; }

# An old project, an active one, and folders that only look like build output.
fill "$C/old/node_modules"; touch "$C/old/package.json" "$C/old/package-lock.json"; age "$C/old"
fill "$C/nolock/node_modules"; touch "$C/nolock/package.json"; age "$C/nolock"
fill "$C/active/node_modules"; touch "$C/active/package.json" "$C/active/yarn.lock"
fill "$C/notes/node_modules"
fill "$C/novel/build"; fill "$C/novel/target"; fill "$C/novel/dist"
fill "$C/spaced out's/.build"; touch "$C/spaced out's/Package.swift"; age "$C/spaced out's"
fill "$C/py/.venv"; touch "$C/py/.venv/pyvenv.cfg"; age "$C/py"
for r in ignored tracked plain; do
  fill "$C/$r/dist"; touch "$C/$r/package.json"; git -C "$C/$r" init -q 2>/dev/null
done
echo dist >"$C/ignored/.gitignore"
git -C "$C/tracked" add -f dist
age "$C/ignored"
mkdir -p "$WORKDIR/outside/precious"; fill "$WORKDIR/outside/precious"
ln -s "$WORKDIR/outside/precious" "$C/old/.next"; touch -h -t 202001010000 "$C/old/.next" "$C/old"
fill "$HOME/.npm/_cacache"
fill "$HOME/Library/Developer/Xcode/DerivedData/App"
fill "$HOME/Library/Caches/JetBrains" 60
fill "$HOME/Library/Caches/com.apple.Thing" 60
fill "$HOME/Library/Caches/BigApp" 60
fill "$HOME/Library/Caches/SmallApp" 2
fill "$HOME/Documents/photos"

before="$(find "$HOME" "$WORKDIR/outside" | sort)"
scan="$(silky clean --tsv)"
assert_eq "scan changes nothing" "$before" "$(find "$HOME" "$WORKDIR/outside" | sort)"
check "human list works" silky clean

assert_eq "old node_modules is recommended" 1 "$(field "$C/old/node_modules" 3)"
assert_eq "no lockfile: not recommended" 0 "$(field "$C/nolock/node_modules" 3)"
assert_eq "active project: not recommended" 0 "$(field "$C/active/node_modules" 3)"
assert_eq "paths with spaces and quotes work" 1 "$(field "$C/spaced out's/.build" 3)"
assert_eq "python environment: not recommended" 0 "$(field "$C/py/.venv" 3)"
assert_eq "git-ignored dist is recommended" 1 "$(field "$C/ignored/dist" 3)"
assert_eq "other app caches: not recommended" 0 "$(field "$HOME/Library/Caches/BigApp" 3)"
assert_eq "npm cache is recommended" 1 "$(field "$HOME/.npm/_cacache" 3)"
for hidden in "$C/notes/node_modules" "$C/novel/build" "$C/novel/target" "$C/novel/dist" "$C/tracked/dist" \
  "$C/plain/dist" "$C/old/.next" "$HOME/Library/Caches/JetBrains" "$HOME/Library/Caches/com.apple.Thing" \
  "$HOME/Library/Caches/SmallApp" "$HOME/Documents/photos"; do
  assert_eq "never listed: ${hidden#"$WORKDIR"/}" "" "$(row "$hidden")"
done

export SILKY_MOCK_RUNNING="Xcode"
scan="$(silky clean --tsv)"
assert_eq "Xcode open blocks its build data" "Xcode" "$(field "$HOME/Library/Developer/Xcode/DerivedData" 7)"
out="$(printf '%s\n' "$HOME/Library/Developer/Xcode/DerivedData" | silky clean --paths-from-stdin)"
assert_contains "blocked item is skipped" "$out" "Quit Xcode first"
export SILKY_MOCK_RUNNING=""

# Requests that must be refused.
for evil in "$HOME" "$HOME/Documents" "$HOME/Documents/photos" "/" "/etc" "$C" "$C/old" "$C/old/.next" "$C/novel/dist" \
  "$C/old/../novel/build" "$C/old/node_modules/" "relative/node_modules" "$HOME/Library/Caches/com.apple.Thing" \
  "$HOME/Library/Caches" "$WORKDIR/outside/precious"; do
  out="$(printf '%s\n' "$evil" | silky clean --paths-from-stdin)"
  assert_contains "refuses $evil" "$out" "skipped"
done
assert_eq "refused requests removed nothing" "$before" "$(find "$HOME" "$WORKDIR/outside" | sort)"

out="$(printf '%s\n' "$C/old/node_modules" | silky clean --paths-from-stdin --dry-run)"
assert_contains "dry run reports" "$out" "would-remove"
check "dry run keeps files" test -d "$C/old/node_modules"

out="$(printf '%s\n%s\n' "$C/nolock/node_modules" "$C/spaced out's/.build" | silky clean --paths-from-stdin)"
assert_eq "chosen items are removed" 2 "$(printf '%s\n' "$out" | grep -c '^removed')"
check_not "chosen folder is gone" test -e "$C/nolock/node_modules"
check "its project is still there" test -f "$C/nolock/package.json"

silky clean --recommended >/dev/null
check_not "recommended: old node_modules gone" test -e "$C/old/node_modules"
check "cache folder itself stays" test -d "$HOME/.npm/_cacache"
assert_eq "cache folder is empty" "" "$(ls -A "$HOME/.npm/_cacache")"
for keep in "$C/active/node_modules/blob" "$C/py/.venv/blob" "$C/plain/dist/blob" "$C/tracked/dist/blob" "$C/novel/build/blob" \
  "$HOME/Library/Caches/BigApp/blob" "$HOME/Library/Caches/JetBrains/blob" "$WORKDIR/outside/precious/blob" "$C/old/package.json"; do
  check "kept ${keep#"$WORKDIR"/}" test -f "$keep"
done
assert_contains "nothing left to recommend" "$(silky clean --recommended)" "Nothing recommended"

# A file that can't be deleted is reported, not hidden.
fill "$HOME/.npm/_cacache/stuck"; chmod 500 "$HOME/.npm/_cacache/stuck"
out="$(silky clean --recommended --tsv)"; rc=$?
chmod 700 "$HOME/.npm/_cacache/stuck"
assert_contains "failure is reported" "$out" "failed"
assert_eq "failure sets the exit code" 1 "$rc"

# Without git, ambiguous names are left alone.
export SILKY_MOCK_DEVTOOLS=0
fill "$C/ignored/dist"; age "$C/ignored"
scan="$(silky clean --tsv)"
assert_eq "no git: dist is not offered" "" "$(row "$C/ignored/dist")"
export SILKY_MOCK_DEVTOOLS=1

# Project folders
mkdir -p "$WORKDIR/disk/work"; fill "$WORKDIR/disk/work/app/.build"; touch "$WORKDIR/disk/work/app/Package.swift"
silky folders add "$WORKDIR/disk/work" >/dev/null
silky folders add "$WORKDIR/disk/work" >/dev/null
assert_eq "folder is added once" 1 "$(silky folders | grep -c disk/work)"
scan="$(silky clean --tsv)"
assert_contains "added folder is scanned" "$scan" "disk/work/app/.build"
out="$(printf '%s\n' "$WORKDIR/disk/work/app/.build" | silky clean --paths-from-stdin)"
assert_contains "added folder can be cleaned" "$out" "removed"
silky folders remove "$WORKDIR/disk/work" >/dev/null
assert_not_contains "folder is removed" "$(silky folders)" "disk/work"
check_not "home can't be a project folder" silky folders add "$HOME"
check_not "/ can't be a project folder" silky folders add /
check_not "Library can't be a project folder" silky folders add "$HOME/Library/Caches"

# A tab or line break in a folder name must not point at another folder.
T="$(printf '\t')"
fill "$C/victim/work"; age "$C/victim"
trick="$C/victim${T}1${T}projects${T}x"
fill "$trick/node_modules"; touch "$trick/package.json" "$trick/yarn.lock"; age "$trick"
broken="$C/victim
2"
fill "$broken/node_modules"; touch "$broken/package.json" "$broken/yarn.lock"; age "$broken"
fill "$HOME/Library/Caches/BigApp${T}1" 60
scan="$(silky clean --tsv)"
assert_not_contains "names with tabs or line breaks are never listed" "$scan" "victim"
assert_eq "nor are such caches" 0 "$(field "$HOME/Library/Caches/BigApp" 3 | grep -c 1)"
printf '%s\n' "$C/victim" | silky clean --paths-from-stdin >/dev/null
silky clean --recommended >/dev/null 2>&1
check "the folder they imitate is untouched" test -f "$C/victim/work/blob"
check "and so are they" test -f "$trick/node_modules/blob"

# Old files in Downloads and Desktop. The clock is moved, because the change
# time that decides what is old can't be faked.
D="$HOME/Downloads"
days() { export SILKY_TEST_NOW="$(($(date +%s) + $1 * 86400))"; }
old() { silky clean --tsv --old-files; }
mkdir -p "$D/holiday" "$D/repo/.git" "$HOME/Desktop"
for f in "$D/setup.dmg" "$D/movie.mov" "$D/holiday/a.jpg" "$D/repo/x" "$D/sub.mov" "$HOME/Desktop/it's old.mov"; do
  dd if=/dev/zero of="$f" bs=1m count=2 2>/dev/null
done
touch -t 201901010000 "$D/movie.mov"
ln -s "$D/movie.mov" "$D/link.mov"
days 5; assert_not_contains "a new file with an old date is not old" "$(old)" "movie.mov"
days 20; scan="$(old)"
assert_contains "installers are listed after 14 days" "$(field "$D/setup.dmg" 6)" "Installer. In Downloads, not used for 20 days."
assert_eq "other files are not" "" "$(row "$D/movie.mov")"
days 100; scan="$(old)"
for f in "$D/movie.mov" "$D/holiday" "$HOME/Desktop/it's old.mov"; do
  assert_eq "listed after 90 days: ${f##*/}" "files" "$(field "$f" 4)"
done
assert_eq "old files are never recommended" "" "$(printf '%s\n' "$scan" | awk -F '\t' '$4 == "files" && $3 != 0')"
assert_eq "git projects are not listed" "" "$(row "$D/repo")"
assert_eq "links are not listed" "" "$(row "$D/link.mov")"
assert_not_contains "nothing personal is listed unless asked" "$(silky clean --tsv)" "$D"
export SILKY_MOCK_OPENED="$D/sub.mov|$(date -r $((SILKY_TEST_NOW - 86400)) '+%Y-%m-%d %H:%M:%S %z')"
assert_not_contains "a file opened yesterday is not old" "$(old)" "sub.mov"
silky clean --recommended --old-files >/dev/null
check "--recommended leaves old files alone" test -f "$D/movie.mov"
out="$(printf '%s\n' "$D/movie.mov" | silky clean --paths-from-stdin --dry-run)"
check "dry run keeps old files" test -f "$D/movie.mov"
out="$(printf '%s\n' "$D/movie.mov" "$HOME/Desktop/it's old.mov" "$D/sub.mov" "$D/repo" "$D" "$D/holiday/a.jpg" "$D/link.mov" | silky clean --paths-from-stdin)"
assert_eq "chosen old files go to the Trash" 2 "$(printf '%s\n' "$out" | grep -c '^trashed')"
assert_eq "everything else is refused" 5 "$(printf '%s\n' "$out" | grep -c '^skipped')"
check "the file is in the Trash, not deleted" test -f "$HOME/.Trash/movie.mov"
check "unchosen files stay" test -f "$D/setup.dmg"
days 0; assert_contains "a file that is no longer old is refused" "$(printf '%s\n' "$D/setup.dmg" | silky clean --paths-from-stdin)" "skipped"

# Folders that macOS blocks are reported, not silently left out.
chmod 300 "$D" "$C"
scan="$(old)"; out="$(silky clean --old-files)"
assert_eq "blocked Downloads is reported" "blocked" "$(field "$D" 4)"
assert_eq "blocked project folder is reported" "blocked" "$(field "$(cd -P "$C" && pwd)" 4)"
assert_contains "and explained" "$out" "Files & Folders"
assert_contains "a blocked folder can't be cleaned" "$(printf '%s\n' "$D" | silky clean --paths-from-stdin)" "skipped"
chmod 700 "$D" "$C"
unset SILKY_TEST_NOW SILKY_MOCK_OPENED

# Spotlight
export SILKY_MOCK_INDEXED="$C"
assert_contains "indexed folder is reported" "$(silky spotlight)" "indexed   $C"
export SILKY_MOCK_INDEXED=""
assert_contains "excluded folder is reported" "$(silky spotlight)" "excluded  $C"
teardown_fixture
finish
