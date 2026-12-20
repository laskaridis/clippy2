#!/bin/bash
# Runs after EnterWorktree. Allows direnv and restores .claude/skills symlinks,
# which the worktree copy skips.
cwd=$(jq -r '.cwd')
direnv allow "$cwd"

main=$(dirname "$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir)")
if [ -d "$main/.claude/skills" ]; then
  mkdir -p "$cwd/.claude/skills"
  cp -RPn "$main/.claude/skills/." "$cwd/.claude/skills/"
fi

# The worktree copy also skips .venv symlinks (bin/python), so restore them.
if [ -d "$main/.venv/bin" ] && [ -d "$cwd/.venv/bin" ]; then
  cp -RPn "$main/.venv/bin/." "$cwd/.venv/bin/"
fi
