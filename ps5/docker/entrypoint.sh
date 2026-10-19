#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - the container's entry point.
#
# PS5_HOST (the console's address, passed through by docker.sh) goes into PS5_Vulkan's .env, where
# its deploy, run and FTP tools read it. Then the command runs in the repository's folder.
#
# SPDX-License-Identifier: MIT
set -euo pipefail
if [[ -n ${PS5_HOST:-} ]]; then
    printf 'PS5_HOST=%s\n' "$PS5_HOST" > /ps5/PS5_Vulkan/.env
fi
# the bind-mounted repository belongs to someone else: let git work in it and its submodules
git config --global --add safe.directory '*'
exec "$@"
