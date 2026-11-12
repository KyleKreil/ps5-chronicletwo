#!/usr/bin/env bash
# Host tests for the console layer's pure logic (runs on Linux or macOS).
# SPDX-License-Identifier: MIT
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
cc -std=c11 -D_GNU_SOURCE -Wall -Werror -I"$here/../src" "$here/test_env_file.c" "$here/../src/env_file.c" -o "$out/test_env_file"
"$out/test_env_file"
cc -std=c11 -D_GNU_SOURCE -Wall -Werror -I"$here/../src" "$here/test_data_check.c" "$here/../src/data_check.c" -o "$out/test_data_check"
"$out/test_data_check"
