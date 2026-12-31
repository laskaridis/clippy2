#!/bin/bash
# Fails when the staged or committed changes of a branch edit, rename or delete an ADR that is accepted on main.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

if ! base=$(git merge-base origin/main HEAD); then
  echo "Cannot compare the ADRs with origin/main. Fetch it with its history first." >&2
  exit 1
fi

failed=0
# A rename counts as a deletion of the old file. In CI nothing is staged, so the index holds the branch's commits.
while IFS= read -r adr; do
  # Older ADRs have the status on its own line, newer ones after "**Status:**".
  if git show "$base:$adr" | grep -E '^(\*\*Status:\*\* *)?Accepted' > /dev/null; then
    echo "$adr is accepted and must not change. Propose a new ADR instead." >&2
    failed=1
  fi
done < <(git diff --cached --no-renames --name-only --diff-filter=MDT "$base" -- 'docs/adrs/*.md')
exit "$failed"
