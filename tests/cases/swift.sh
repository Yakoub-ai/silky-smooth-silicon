. "$(dirname "$0")/../lib.sh"
cd "$ROOT/app" || exit 1
if out="$(swift run -q SilkyChecks 2>&1)"; then pass "Swift checks"; else fail "Swift checks" "$out"; fi
finish
