#!/bin/bash
# Starts Docker and the local services in a Claude Code cloud session and prepares the database. Installed as
# clippy-up by cloud-setup.sh. Docker has to be started in each session, because no process outlives the setup.
set -euo pipefail
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.."

if ! docker info > /dev/null 2>&1; then
  nohup dockerd > /var/log/dockerd.log 2>&1 &
  timeout 60 bash -c 'until docker info > /dev/null 2>&1; do sleep 1; done' ||
    { echo "Docker did not start. See /var/log/dockerd.log." >&2; exit 1; }
fi
make local:env:up
cd web
bin/rails db:prepare
bin/rails tailwindcss:build
