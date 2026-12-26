#!/usr/bin/env bash
# Checks every shell script with ShellCheck (brew install shellcheck).
set -euo pipefail
cd "$(dirname "$0")/.."
{
  git grep -lIz '^#!.*bash' -- ':!*.md' ':!*.yml'
  git ls-files -z '*.sh'
} | sort -zu | xargs -0 shellcheck --severity=warning
echo "Shell scripts: no problems found"
