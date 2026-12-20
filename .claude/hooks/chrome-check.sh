#!/bin/bash
# Runs after Edit or Write. Checks a file Claude changed in extensions/chrome and reports failures back to Claude.
file=$(jq -r '.tool_input.file_path // empty')
root="$CLAUDE_PROJECT_DIR/extensions/chrome"

case "$file" in
  "$root"/node_modules/*) exit 0 ;;
  "$root"/*) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0
cd "$root" || exit 0

failed=0
run() {
  if ! out=$("$@" 2>&1); then
    printf '$ %s\n%s\n\n' "$*" "$out" >&2
    failed=1
  fi
}

run pnpm exec prettier --check --ignore-unknown "$file"
case "$file" in
  *.js)
    run pnpm exec eslint --max-warnings 0 "$file"
    # tsc cannot check one file against tsconfig.json, so check the whole (small) project.
    run pnpm typecheck
    run pnpm exec vitest related --run --passWithNoTests "$file"
    ;;
esac

[ "$failed" -eq 0 ] || exit 2
