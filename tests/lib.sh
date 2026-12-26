#!/usr/bin/env bash
# Shared test helpers. Every hardware and system command is mocked, so tests
# never change this Mac's settings.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SILKY="$ROOT/cli/silky"
PASS=0
FAIL=0
WORKDIR=""

pass() { PASS=$((PASS + 1)); if [ "${VERBOSE:-0}" = "1" ]; then printf '  PASS  %s\n' "$1"; fi; }
fail() { FAIL=$((FAIL + 1)); printf '  FAIL  %s\n        %s\n' "$1" "${2:-}"; }

check() { # check "name" command...
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then pass "$name"; else fail "$name" "failed: $*"; fi
}
check_not() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then fail "$name" "should fail: $*"; else pass "$name"; fi
}
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected [$2] got [$3]"; fi; }
assert_contains() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing [$3] in: $2" ;; esac; }
assert_not_contains() { case "$2" in *"$3"*) fail "$1" "unexpected [$3] in: $2" ;; *) pass "$1" ;; esac; }

log() { cat "$WORKDIR/cmd.log"; }
clear_log() { : >"$WORKDIR/cmd.log"; }
state() { sed -n "s/^$1=//p" "$WORKDIR/state.env" | tr -d '"'; }
set_state() { sed -i '' "s/^$1=.*/$1=$2/" "$WORKDIR/state.env"; }
silky() { /bin/bash "$SILKY" "$@"; }
# Writes only: the log lines that change something.
writes() { grep -E '^(sudo|pmset -[abc]|sysctl iogpu.*=|osascript -e)' "$WORKDIR/cmd.log" || true; }

setup_fixture() {
  WORKDIR="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/silky-test.XXXXXX")" && pwd -P)"
  mkdir -p "$WORKDIR/bin" "$WORKDIR/home/Documents" "$WORKDIR/home/.claude" "$WORKDIR/sudoers" "$WORKDIR/apps"
  cp "$ROOT/tests/mocks/"* "$WORKDIR/bin/"
  chmod +x "$WORKDIR/bin/"*
  cp "$ROOT/tests/fixtures/$1/meta.env" "$WORKDIR/state.env"
  : >"$WORKDIR/cmd.log"
  export HOME="$WORKDIR/home"
  export PATH="$WORKDIR/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  export SILKY_TEST=1 SILKY_DRY_RUN=0
  export SILKY_PMSET_STATE="$WORKDIR/state.env" SILKY_CMD_LOG="$WORKDIR/cmd.log"
  export SILKY_SUDOERS_DIR="$WORKDIR/sudoers" SILKY_APPS_DIR="$WORKDIR/apps"
  export SILKY_MOCK_SUDO_OK=1 SILKY_MOCK_OSASCRIPT_OK=1 SILKY_MOCK_ICLOUD_SYNC=0
  export SILKY_TEST_TEMP="$WORKDIR/temp"; mkdir "$WORKDIR/temp"
  export SILKY_MOCK_RUNNING="" SILKY_MOCK_INDEXED="" SILKY_MOCK_DEVTOOLS=1 SILKY_MOCK_SIMCTL=1
}

teardown_fixture() {
  case "$WORKDIR" in */silky-test.*) rm -rf "$WORKDIR" ;; esac
  WORKDIR=""
}
trap teardown_fixture EXIT

finish() {
  printf 'COUNT %s %s\n' "$PASS" "$FAIL"
  [ "$FAIL" -eq 0 ]
}
