#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - extract your PAL disc for the console, on this computer.
#
#   ps5/tools/extract-data.sh "/path/to/Dark Chronicle (PAL).iso"
#
# Builds upstream's own extractor, dc2data, for this host (build/host, with upstream's minimal LGPL
# FFmpeg from tools/kazarov/scripts/build/kz-ffmpeg in .deps/ffmpeg-host), and extracts data.zip and
# data.json into dist/<TITLE_ID>/, beside the app (PS5_DIST_DIR instead of dist/, as in
# link-title.sh). Then copy that folder over FTP to /data/homebrew/<TITLE_ID>/.
#
# The console has no setup window (kazarov.patch: no desktop feature), so this is the only way the
# data gets there. Nothing of the disc is ever committed (.gitignore: dist/).
#
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
iso=${1:?usage: extract-data.sh ISO}
ct="$root/vendor/ChronicleTwo"
host="${PS5_HOST_BUILD_DIR:-$root/build/host}"
ffmpeg="$root/.deps/ffmpeg-host"

# upstream as it is: the host build needs none of the console's patches, but takes them harmlessly
bash "$root/ps5/tools/setup-source.sh"
# (built again when it lacks the mpegvideo demuxer kazarov.patch adds, which .pss movies need)
if [[ ! -f $ffmpeg/.mpegvideo ]]; then
    rm -rf "$ffmpeg"
    python3 "$ct/tools/kazarov/scripts/build/kz-ffmpeg" --out "$ffmpeg"
    touch "$ffmpeg/.mpegvideo"
fi
if [[ ! -f $host/build.ninja ]]; then
    cmake -S "$ct" -B "$host" -G Ninja -DPLATFORM=PC -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_COMPILER="${CXX:-clang++}" -DCT_BUILD_TESTS=OFF -DCT_ENABLE_TRACY=OFF \
        -DKZ_FFMPEG_DIR="$ffmpeg"
fi
ninja -C "$host" dc2data
dc2data=$(find "$host" -name dc2data -type f -perm -u+x | head -1)
[[ -n $dc2data ]] || { echo "extract-data.sh: no dc2data in $host" >&2; exit 1; }
title=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["titleId"])' "$root/ps5/sce_sys/param.json")
app="${PS5_DIST_DIR:-$root/dist}/$title"
mkdir -p "$app"
# dc2data takes <game-root>/data and writes data.zip and data.json into the game root, $app (as
# DC2_DATA=/app0/data makes /app0 the root on the console: ps5/src/startup.c)
"$dc2data" extract "$iso" "$app/data"
"$dc2data" check "$app/data"
echo "==> $app: data.zip and data.json added"
