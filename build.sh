#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - the whole build on an Arch-based Linux host, no Docker.
#
#   ./build.sh                          build the app into dist/<TITLE_ID>/
#   ./build.sh "/path/to/disc.iso"      ... and add your PAL disc's data to it
#
# Installs missing packages (asks first, through sudo), fetches the PS5 stack into .deps/stack/,
# builds RADV once, then runs ps5/tools/build.sh. Finished steps are skipped on later runs.
# Each step's output is in build/logs/.
#
#   PS5_STACK_DIR   where PS5_PayloadSDK, PS5_Mesa and PS5_Vulkan are (default .deps/stack)
#   JOBS            parallel compile jobs for this repository's steps (default: all cores)
#
# SPDX-License-Identifier: MIT
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd "$root"
iso=${1:-}
[[ $iso == -h || $iso == --help ]] && { sed -n '2,15s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0; }
if [[ -n $iso ]]; then
    [[ $iso == /* ]] || iso="${OLDPWD:-$root}/$iso"
    [[ -f $iso ]] || { echo "build.sh: no disc image at $iso" >&2; exit 2; }
fi

stack=${PS5_STACK_DIR:-$root/.deps/stack}
vulkan="$stack/PS5_Vulkan"
# the same revision as ps5/docker/Dockerfile
vulkan_revision=$(sed -n 's/^ARG PS5_VULKAN_REVISION=//p' ps5/docker/Dockerfile)
logs="$root/build/logs"

# ---- packages -----------------------------------------------------------------------------------
# the list ps5/docker/Dockerfile installs
packages=(base-devel clang llvm lld libclc spirv-llvm-translator spirv-headers
    python python-pip python-mako python-markupsafe python-ply python-packaging python-yaml
    git curl wget unzip tar rsync pkgconf cmake ninja meson glslang nasm ccache bison flex
    rustup sdl3 vulkan-headers vulkan-icd-loader)
command -v pacman > /dev/null || {
    echo "build.sh: needs an Arch-based host (pacman). Use ps5/tools/docker.sh instead." >&2
    exit 2
}
mapfile -t missing < <(pacman -T "${packages[@]}" || true)
if ((${#missing[@]})); then
    echo "Missing packages: ${missing[*]}"
    sudo pacman -S --needed "${missing[@]}" || {
        echo "build.sh: packages not installed. If downloads failed, update first: sudo pacman -Syu" >&2
        exit 1
    }
fi

# ---- progress -----------------------------------------------------------------------------------
total=7
[[ -n $iso ]] && total=8
number=0
mkdir -p "$logs"
trap 'trap - INT TERM; printf "\nInterrupted.\n"; kill 0' INT TERM

clock() { printf '%d:%02d' $(($1 / 60)) $(($1 % 60)); }

# step NAME FUNCTION: run FUNCTION with its output in a log, showing a spinner, the elapsed time
# and, when the log has ninja's [done/total] counters, a bar
step() {
    local name=$1 log start pid status=0 frame=0 line done_ of percent bar width
    number=$((number + 1))
    log="$logs/$number-$2.log"
    start=$SECONDS
    ("$2") > "$log" 2>&1 < /dev/null &
    pid=$!
    if [[ -t 1 ]]; then
        local spin='|/-\'
        while kill -0 "$pid" 2> /dev/null; do
            line=$(tail -c 4000 "$log" | tr '\r' '\n' | grep -oE '\[ *[0-9]+/[0-9]+\]' | tail -1 || true)
            bar=
            if [[ $line =~ ([0-9]+)/([0-9]+) ]]; then
                done_=${BASH_REMATCH[1]} of=${BASH_REMATCH[2]}
                if ((of > 0)); then
                    percent=$((done_ * 100 / of))
                    bar=$(printf '%*s' $((percent / 5)) '' | tr ' ' '#')
                    bar=$(printf ' [%-20s] %3d%% (%d/%d)' "$bar" "$percent" "$done_" "$of")
                fi
            fi
            width=$(tput cols 2> /dev/null || echo 80)
            line=$(printf '[%d/%d] %s %s %s%s' "$number" "$total" "${spin:frame++%4:1}" "$name" \
                "$(clock $((SECONDS - start)))" "$bar")
            printf '\r\033[K%s' "${line:0:width-1}"
            sleep 0.3
        done
        printf '\r\033[K'
    else
        echo "[$number/$total] $name ..."
    fi
    wait "$pid" || status=$?
    if ((status)); then
        printf '[%d/%d] FAILED: %s after %s\n\n' "$number" "$total" "$name" "$(clock $((SECONDS - start)))"
        tail -n 30 "$log"
        printf '\nFull log: %s\n' "$log"
        exit "$status"
    fi
    printf '[%d/%d] done: %s (%s)\n' "$number" "$total" "$name" "$(clock $((SECONDS - start)))"
}

# ---- steps --------------------------------------------------------------------------------------
rust_toolchains() {
    rustup toolchain list | grep -q '^nightly' ||
        rustup toolchain install nightly --profile minimal --component rust-src
    rustup component add rust-src --toolchain nightly
    rustup target add x86_64-unknown-freebsd --toolchain nightly
    rustup toolchain list | grep -q '^1\.99\.0' || rustup toolchain install 1.99.0 --profile minimal
}

sources() {
    [[ -f vendor/ChronicleTwo/tools/kazarov/Cargo.toml ]] ||
        git submodule update --init --recursive --progress vendor/ChronicleTwo
    mkdir -p "$stack"
    local repo
    for repo in PS5_PayloadSDK PS5_Mesa PS5_Vulkan; do
        [[ -d $stack/$repo/.git ]] ||
            git clone --progress "https://github.com/mihawk-99/$repo" "$stack/$repo"
    done
    git -C "$vulkan" checkout -q "$vulkan_revision"
}

radv() {
    local archive="$vulkan/.deps/native/radv-release/lib/libvulkan_radeon.ps5.a"
    local stamp="$vulkan/.deps/.chronicletwo-radv"
    if [[ -f $archive && -f $stamp && $(< "$stamp") == "$vulkan_revision" ]]; then
        echo "RADV is already built"
        return
    fi
    cd "$vulkan"
    make doctor || true
    make deps
    bash tools/build-radv.sh release
    [[ -f $archive ]]
    echo "$vulkan_revision" > "$stamp"
}

# the host packaging tool and libc.prx, built as ps5/docker/Dockerfile builds them
packaging() {
    cd "$vulkan"
    make runtime/libc.prx
    [[ -x build/host/ps5-native-tool ]] && return
    mkdir -p build/host
    local zlib
    zlib=$(find .deps/native/zlib/root -type f -name libz.a -print -quit)
    clang++ -std=c++20 -O2 -I .deps/native/zlib/root/usr/include \
        tooling/native/native_app_builder.cpp tooling/native/self_container.cpp \
        tooling/native/elf_object.cpp tooling/native/sce_module_writer.cpp \
        "$zlib" -o build/host/ps5-native-tool
}

libraries() {
    bash ps5/tools/setup-source.sh
    local script
    for script in sdk sdl volk libiconv ffmpeg; do
        echo "==> $script"
        bash "ps5/tools/setup-$script.sh"
    done
}

game() { bash ps5/tools/build.sh; }

check() {
    local title app
    title=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["titleId"])' ps5/sce_sys/param.json)
    app="dist/$title"
    [[ -s $app/eboot.bin && -s $app/sce_module/libc.prx ]]
}

data() { bash ps5/tools/extract-data.sh "$iso"; }

export PS5_VULKAN_DIR=$vulkan
export PS5_PAYLOAD_SDK_FORK="$stack/PS5_PayloadSDK"
export PS5_CLANG=${PS5_CLANG:-/usr/bin/clang}
export JOBS=${JOBS:-$(nproc)}
# a fresh rustup has no default toolchain: use upstream's pin for this run, without changing yours
rustup default > /dev/null 2>&1 || export RUSTUP_TOOLCHAIN=1.99.0

began=$SECONDS
step "Rust toolchains" rust_toolchains
step "Fetching sources" sources
step "RADV graphics driver (slow the first time)" radv
step "Packaging tools" packaging
step "Console libraries" libraries
step "Building the game" game
step "Checking the output" check
[[ -n $iso ]] && step "Extracting disc data" data

printf '\nBuilt in %s: %s\n' "$(clock $((SECONDS - began)))" "$root/dist/"
if [[ -n $iso ]]; then
    printf 'The game data is in it: copy the whole title folder to the console.\n'
else
    printf 'No disc image given. For the game data: ./build.sh "/path/to/Dark Chronicle (PAL).iso"\n'
fi
