#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - the container's entry point.
#
# Runs the command in the repository's folder.
#
# SPDX-License-Identifier: MIT
set -euo pipefail
# the bind-mounted repository belongs to someone else: let git work in it and its submodules
git config --global --add safe.directory '*'
exec "$@"
