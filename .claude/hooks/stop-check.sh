#!/bin/bash
# Runs when Claude finishes a turn. Runs the full checks of each project with uncommitted changes and, on failure,
# makes Claude continue to fix them.

# Claude is already fixing a failure reported by this hook. Let it stop, so a failure it cannot fix (a missing env
# variable, no network for an audit) does not keep it looping.
[ "$(jq -r '.stop_hook_active')" = "true" ] && exit 0
cd "$CLAUDE_PROJECT_DIR" || exit 0

failed=0
check() {
  [ -n "$(git status --porcelain -- "$1")" ] || return 0
  if ! out=$(make "$2" 2>&1); then
    # The first error is often the cause and the summary is at the end, so keep both.
    if [ "$(wc -l <<<"$out")" -gt 120 ]; then
      out="$(head -n 60 <<<"$out")"$'\n[...]\n'"$(tail -n 60 <<<"$out")"
    fi
    printf '$ make %s\n%s\n\n' "$2" "$out" >&2
    failed=1
  fi
}

check web web:check
check extensions/chrome chrome:check

[ "$failed" -eq 0 ] || exit 2
