#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - volk at the Vulkan header version RADV was built with; prints its path.
#
#   ps5/tools/setup-volk.sh       clone into .deps/volk (once)
#
# The title links RADV, which exports one entry point, vk_icdGetInstanceProcAddr; Kazarov's renderer
# calls vk* directly. volk turns each vk* into a function pointer it loads from that entry
# (ps5/src/volk_ps5.c, kazarov.patch's renderer.cpp), with no change at the call sites.
#
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
vulkan=$(cd -- "${PS5_VULKAN_DIR:-$root/../PS5_Vulkan}" && pwd)
header="$vulkan/.deps/native/radv-release/include/vulkan/vulkan_core.h"
[[ -f $header ]] || { echo "setup-volk.sh: no $header (build PS5_Vulkan's RADV release first)" >&2; exit 2; }
patch=$(sed -n 's/^#define VK_HEADER_VERSION \([0-9]*\)$/\1/p' "$header")
dir="$root/.deps/volk"
{
    [[ -d $dir/.git ]] || git clone -q https://github.com/zeux/volk "$dir"
    want="vulkan-sdk-1.4.$patch.0"
    if ! git -C "$dir" rev-parse -q --verify "refs/tags/$want" > /dev/null; then
        # no SDK release at exactly that header version: the newest 1.4 one not newer than it
        want=$(git -C "$dir" tag -l 'vulkan-sdk-1.4.*' | sort -V |
            awk -F. -v p="$patch" '$3 <= p' | tail -1)
    fi
    git -C "$dir" checkout -q "$want"
} >&2
echo "$dir"
