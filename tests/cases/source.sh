. "$(dirname "$0")/../lib.sh"
cd "$ROOT" || exit 1
for f in install.sh cli/silky cli/lib/*.sh scripts/*.sh tests/*.sh tests/cases/*.sh; do check "syntax $f" /bin/bash -n "$f"; done
if command -v shellcheck >/dev/null; then check "shellcheck" shellcheck -x -P cli/lib -S warning install.sh cli/silky cli/lib/*.sh scripts/*.sh; fi
check "Info.plist is valid" plutil -lint app/Resources/Info.plist
check_not "no third-party Swift packages" grep -q '\.package(' app/Package.swift
for c in $(sed -n 's/^  silky \([a-z]*\).*/\1/p' cli/silky | sort -u); do check "help command $c is real" grep -Eq "^  (help\\|-h.*|version.*|$c)\\)" cli/silky; done
# The app and the command are only connected by these words.
for flag in $(grep -rhoE '"--[a-z-]+"' app/Sources/SilkySmoothSilicon/AppModel*.swift | tr -d '"' | sort -u); do
  check "the command knows $flag, which the app sends" grep -Erq -- "(^|[ |])$flag(\\)|\\|)" cli/lib
done
for word in $(grep -rhoE '(cli\.run|change|run)\(\["[a-z]+"' app/Sources/SilkySmoothSilicon | grep -oE '"[a-z]+"' | tr -d '"' | sort -u); do
  check "the command knows '$word', which the app sends" grep -Eq "^  $word\)" cli/silky
done
finish
