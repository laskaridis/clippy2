#!/bin/bash
# Installs the tools and dependencies of the project in a Claude Code cloud session (Ubuntu 24.04, x64). Runs at the
# start of every session from the SessionStart hook, and in the setup script of the cloud environment to warm its cache.
# Skips what is already installed in the right version. Does nothing on other machines.
[ "${CLAUDE_CODE_REMOTE:-}" = "true" ] || exit 0

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT" || exit 1
BIN=$HOME/.local/bin # Comes before the preinstalled tools on PATH
GH=https://github.com
LOGS=$(mktemp -d)
trap 'rm -rf "$LOGS"' EXIT
mkdir -p "$BIN"
export PATH="$BIN:$PATH" PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"

version() { awk -v tool="$1" '$1 == tool { print $2 }' .tool-versions; }
RUBY=$(version ruby)
NODE=$(version nodejs)
PYTHON=$(version python)
PNPM=$(jq -r '.packageManager | ltrimstr("pnpm@") | split("+")[0]' extensions/chrome/package.json)
GITLEAKS=$(awk '/gitleaks\/gitleaks/ { found = 1 } found && /rev:/ { sub("v", "", $2); print $2; exit }' \
  .pre-commit-config.yaml)
# asdf does not manage these, so they are pinned here
GCX=1.12.0 # The version that docs/OBSERVABILITY.md was tested with
DIRENV=2.37.1
PRE_COMMIT=4.7.0

# Unpacks an archive into a folder that appears only when complete, so an interrupted download is not taken for done.
unpack() {
  local url=$1 dir=$2
  shift 2
  rm -rf "$dir" "$dir.partial"
  mkdir -p "$dir.partial"
  curl -fsSL --retry 3 "$url" | tar -x -C "$dir.partial" "$@"
  mv "$dir.partial" "$dir"
}

ruby_and_gems() {
  # The prebuilt Ruby that CI uses. It works only in this folder.
  local dir=/opt/hostedtoolcache/Ruby/$RUBY
  [ -x "$dir/x64/bin/ruby" ] ||
    unpack "$GH/ruby/ruby-builder/releases/download/ruby-$RUBY/ruby-$RUBY-ubuntu-24.04-x64.tar.gz" "$dir" -z
  ln -sf "$dir"/x64/bin/* "$BIN/"
  cd web
  bundle check > /dev/null 2>&1 || bundle install
  gem list --silent -i foreman > /dev/null || gem install --no-document foreman
  ln -sf "$dir"/x64/bin/* "$BIN/"
}

node_and_packages() {
  local dir=/opt/node-$NODE
  [ -x "$dir/bin/node" ] ||
    unpack "https://nodejs.org/dist/v$NODE/node-v$NODE-linux-x64.tar.xz" "$dir" -J --strip-components=1
  ln -sf "$dir"/bin/{node,npm,npx} "$BIN/"
  [ "$("$dir/bin/pnpm" --version 2> /dev/null)" = "$PNPM" ] || npm install -g --prefix "$dir" "pnpm@$PNPM"
  ln -sf "$dir"/bin/{pnpm,pnpx} "$BIN/"
  cd extensions/chrome
  pnpm install --frozen-lockfile
  # Needs cdn.playwright.dev in the allowed hosts of the environment
  timeout 180 pnpm exec playwright install --no-shell chromium
}

command_line_tools() {
  local dir=/opt/clippy-tools
  local gitleaks=$dir/gitleaks-$GITLEAKS gcx=$dir/gcx-$GCX direnv=$dir/direnv-$DIRENV
  [ -d "$gitleaks" ] || unpack \
    "$GH/gitleaks/gitleaks/releases/download/v$GITLEAKS/gitleaks_${GITLEAKS}_linux_x64.tar.gz" "$gitleaks" -z
  [ -d "$gcx" ] || unpack "$GH/grafana/gcx/releases/download/v$GCX/gcx_${GCX}_linux_amd64.tar.gz" "$gcx" -z
  if [ ! -x "$direnv" ]; then
    curl -fsSL --retry 3 -o "$direnv.partial" "$GH/direnv/direnv/releases/download/v$DIRENV/direnv.linux-amd64"
    chmod +x "$direnv.partial"
    mv "$direnv.partial" "$direnv"
  fi
  ln -sf "$gitleaks/gitleaks" "$gcx/gcx" "$BIN/"
  ln -sf "$direnv" "$BIN/direnv"
}

git_hooks() {
  [ "$(pre-commit --version 2> /dev/null)" = "pre-commit $PRE_COMMIT" ] ||
    uv tool install --force "pre-commit==$PRE_COMMIT"
  pre-commit install
}

# Only for the Langfuse hook. The newest uv, because older ones do not know newer Python versions.
python_venv() {
  if [ "$(.venv/bin/python --version 2> /dev/null)" != "Python $PYTHON" ]; then
    uvx uv@latest venv --clear --python "$PYTHON" .venv
  fi
  .venv/bin/python -c "import langfuse" 2> /dev/null || uv pip install --python .venv/bin/python "langfuse>=4.0,<5"
}

# Existing files are kept. On Linux the Grafana container reaches the app's metrics through Docker's bridge.
env_files() {
  if [ ! -f web/.env ]; then
    cp web/.env.example web/.env
    echo "PROMETHEUS_EXPORTER_BIND=172.17.0.1" >> web/.env
  fi
  if [ ! -f deploy/local/.env ]; then
    cp deploy/local/.env.template deploy/local/.env
    echo "METRICS_HOST=172.17.0.1" >> deploy/local/.env
  fi
  ln -sf "$ROOT/bin/cloud-up.sh" "$BIN/clippy-up"
}

# Runs the steps side by side. One that fails does not stop the others and is tried again in the next session.
steps=(ruby_and_gems node_and_packages command_line_tools git_hooks python_venv env_files)
pids=()
for step in "${steps[@]}"; do
  (set -euo pipefail; "$step") > "$LOGS/$step" 2>&1 &
  pids+=($!)
done

failed=0
for i in "${!steps[@]}"; do
  wait "${pids[$i]}" && continue
  failed=1
  printf 'Cloud setup step %s failed:\n%s\n' "${steps[$i]}" "$(tail -n 15 "$LOGS/${steps[$i]}")" | tee /dev/stderr
done
[ "$failed" -eq 1 ] || echo "Cloud setup is complete. Run clippy-up to start Docker, the services and the database."
exit "$failed"
