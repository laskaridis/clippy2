@AGENTS.md

## Claude Code cloud sessions

- `bin/cloud-setup.sh` installs everything above at the start of each cloud session, from the `SessionStart` hook. It
  reads the versions from `.tool-versions` and `.pre-commit-config.yaml`, so change a version there and not in the
  script. Only `gcx`, `direnv` and `pre-commit` are pinned in the script.
- `asdf` is not used in the cloud. The script downloads prebuilt binaries instead.
- Run `clippy-up` once per session to start Docker and the local services and to prepare the database.
