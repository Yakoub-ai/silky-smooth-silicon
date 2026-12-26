#!/usr/bin/env bash
# Runs every test file in parallel. VERBOSE=1 lists passing checks too.
# Pass names to run a subset: tests/run.sh power clean
set -u
cd "$(dirname "$0")" || exit 1
out="$(mktemp -d "${TMPDIR:-/tmp}/silky-run.XXXXXX")"
trap 'rm -rf "$out"' EXIT

if [ "$#" -eq 0 ]; then
  for f in cases/*.sh; do set -- "$@" "$(basename "$f" .sh)"; done
fi
for name in "$@"; do
  /bin/bash "cases/$name.sh" >"$out/$name" 2>&1 &
done
wait

passed=0
failed=0
for name in "$@"; do
  counts="$(grep '^COUNT ' "$out/$name" || true)"
  if [ -z "$counts" ]; then
    echo "== $name: stopped before finishing"
    cat "$out/$name"
    failed=$((failed + 1))
    continue
  fi
  p="$(echo "$counts" | awk '{print $2}')"
  f="$(echo "$counts" | awk '{print $3}')"
  passed=$((passed + p))
  failed=$((failed + f))
  echo "== $name: $p passed, $f failed"
  grep -v '^COUNT ' "$out/$name"
done
echo
echo "Results: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
