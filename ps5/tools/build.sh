#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - build the game into dist/<TITLE_ID>/.
#
#   ps5/tools/build.sh [ninja targets]      (default: darkchronicle)
#
# Applies the console's patches to vendor/ChronicleTwo (setup-source.sh), fetches and builds what the
# console needs (SDL3, the payload SDK, volk, libiconv, FFmpeg), configures upstream's CMake with the
# SDK's toolchain (once) and ps5/cmake/ps5-game.cmake, and builds; the game's link is
# ps5/tools/link-title.sh, which writes dist/<TITLE_ID>/.
#
#   PS5_BUILD_DIR    the build tree (default build/game)
#   PS5_VULKAN_DIR   the PS5_Vulkan checkout (default ../PS5_Vulkan), with its RADV release built
#
# SPDX-License-Identifier: MIT
set -euo pipefail

ps5=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
root=$(dirname "$ps5")
vulkan=$(cd -- "${PS5_VULKAN_DIR:-$root/../PS5_Vulkan}" && pwd)
export PS5_VULKAN_DIR=$vulkan
bash "$ps5/tools/setup-source.sh"
sdl=$(bash "$ps5/tools/setup-sdl.sh")
sdk=$(bash "$ps5/tools/setup-sdk.sh")
volk=$(bash "$ps5/tools/setup-volk.sh")
iconv=$(bash "$ps5/tools/setup-libiconv.sh")
ffmpeg=$(bash "$ps5/tools/setup-ffmpeg.sh")
build=${PS5_BUILD_DIR:-$root/build/game}
ninja=$(command -v ninja || echo "$HOME/.local/bin/ninja")
export PS5_PAYLOAD_SDK=$sdk
export PS5_CLANG=${PS5_CLANG:-$(command -v clang || true)}
# Rust's std, rebuilt for the console with the flags in tools/kazarov/.cargo/config.toml
export CARGO_UNSTABLE_BUILD_STD=std,panic_unwind

if [[ ! -f $build/build.ninja ]]; then
    mkdir -p "$build"
    cmake -S "$root/vendor/ChronicleTwo" -B "$build" -G Ninja -DCMAKE_MAKE_PROGRAM="$ninja" \
        -DCMAKE_TOOLCHAIN_FILE="$sdk/toolchain/prospero.cmake" \
        -DCMAKE_PROJECT_chronicletwo_INCLUDE="$ps5/cmake/ps5-game.cmake" \
        -DPS5_PORT_DIR="$root" -DPS5_VULKAN_DIR="$vulkan" -DPS5_PAYLOAD_SDK="$sdk" \
        -DSDL_DIR="$sdl" -DVOLK_DIR="$volk" -DICONV_DIR="$iconv" -DKZ_FFMPEG_DIR="$ffmpeg" \
        -DGLSLANG_VALIDATOR="$(command -v glslangValidator)" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_VERBOSE_MAKEFILE=OFF > "$build/configure.log" 2>&1 \
        || { tail -60 "$build/configure.log" >&2; exit 1; }
fi
"$ninja" -C "$build" "${@:-darkchronicle}"
