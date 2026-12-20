#!/bin/bash
# Runs after Edit or Write. Checks a Ruby file Claude changed in web/ and reports failures back to Claude.
file=$(jq -r '.tool_input.file_path // empty')
root="$CLAUDE_PROJECT_DIR/web"

case "$file" in
  "$root"/*.rb | "$root"/*.rake | "$root"/Gemfile) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0
cd "$root" || exit 0
rel=${file#"$root"/}

failed=0
run() {
  if ! out=$("$@" 2>&1); then
    printf '$ %s\n%s\n\n' "$*" "$out" >&2
    failed=1
  fi
}

run bundle exec bin/rubocop --force-exclusion "$rel"

case "$rel" in
  app/* | lib/* | config/* | spec/*) run bundle exec reek --force-exclusion "$rel" ;;
esac

# Find the spec for the file by convention: controllers are covered by request specs.
case "$rel" in
  *_spec.rb) spec=$rel ;;
  app/controllers/*_controller.rb) spec=${rel#app/controllers/} spec=spec/requests/${spec%_controller.rb}_spec.rb ;;
  app/*) spec=${rel#app/} spec=spec/${spec%.rb}_spec.rb ;;
  config/initializers/*) spec=spec/${rel#config/} spec=${spec%.rb}_spec.rb ;;
  lib/*) spec=spec/${rel%.rb}_spec.rb ;;
esac
[ -n "$spec" ] && [ -f "$spec" ] && run bundle exec rspec "$spec"

[ "$failed" -eq 0 ] || exit 2
