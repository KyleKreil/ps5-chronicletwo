#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - tools/console-files.py (a shell entry point).
# SPDX-License-Identifier: MIT
exec python3 "$(dirname -- "${BASH_SOURCE[0]}")/console-files.py" "$@"
