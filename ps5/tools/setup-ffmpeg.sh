#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - FFmpeg 8.1.1 (LGPL) for the console, static; prints its prefix.
#
#   ps5/tools/setup-ffmpeg.sh     build into .deps/ffmpeg-ps5 (once a version and script digest)
#
# Adapted from lavavex/rpcs3-PS5's tools/build-ffmpeg.sh (15a751b; itself from mihawk-99's
# PS5_RetroArch). The components are what ChronicleTwo's movie player needs: dc2data remuxes the
# disc's PSS movies into MP4 (the MPEG-2 video copied, the audio as ALAC: kazarov/src/c/movie_mux.c),
# and port/src/video/player.cpp reads them with the mov demuxer and resamples with libswresample.
# Kazarov refuses a GPL or nonfree libavcodec (cmake/KazarovFfmpeg.cmake): no --enable-gpl here.
#
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
version=8.1.1
digest=b6863adde98898f42602017462871b5f6333e65aec803fdd7a6308639c52edf3
prefix="$root/.deps/ffmpeg-ps5"
stamp="$version $(sha256sum "$0" | cut -c1-64)"
if [[ ! -f $prefix/.stamp || $(<"$prefix/.stamp") != "$stamp" ]]; then
    {
        sdk=$(bash "$root/ps5/tools/setup-sdk.sh")
        export PS5_PAYLOAD_SDK="$sdk"
        nasm=$(command -v nasm) || { echo "nasm is required" >&2; exit 2; }
        archive="$root/.deps/downloads/ffmpeg-$version.tar.xz"
        mkdir -p "$root/.deps/downloads"
        [[ -f $archive ]] || curl --fail --location --retry 3 "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz" -o "$archive"
        printf '%s  %s\n' "$digest" "$archive" | sha256sum --check --status || { echo "FFmpeg archive digest mismatch" >&2; exit 1; }
        build="$root/build/ffmpeg-ps5"
        rm -rf -- "$build"; mkdir -p "$build/src"
        tar -xJf "$archive" -C "$build/src" --strip-components=1
        components=(
            --enable-demuxer=mov
            --enable-decoder=mpeg2video --enable-decoder=mpeg1video --enable-decoder=alac
            --enable-decoder=pcm_s16le --enable-decoder=aac --enable-decoder=h264
            --enable-parser=mpegvideo --enable-parser=aac --enable-parser=h264
            --enable-protocol=file
        )
        echo "==> [ffmpeg] configuring $version"
        (cd "$build/src" && ./configure --prefix="$prefix" \
            --enable-cross-compile --target-os=freebsd --arch=x86_64 --cpu=znver2 \
            --cc="$sdk/bin/prospero-clang" --cxx="$sdk/bin/prospero-clang++" --ar="$sdk/bin/prospero-ar" \
            --ranlib="$sdk/bin/prospero-ranlib" --nm="$sdk/bin/prospero-nm" \
            --x86asmexe="$nasm" --pkg-config=false \
            --enable-static --disable-shared --enable-pic --disable-programs --disable-doc \
            --disable-debug --disable-autodetect --disable-avdevice --disable-avfilter \
            --disable-everything --disable-network "${components[@]}" > "$build/configure.log" 2>&1) ||
            { tail -30 "$build/configure.log" >&2; tail -40 "$build/src/ffbuild/config.log" >&2; exit 1; }
        echo "==> [ffmpeg] building"
        make -C "$build/src" -j"${JOBS:-$(nproc)}" > "$build/make.log" 2>&1 || { grep -E "error" "$build/make.log" | head -30 >&2; exit 1; }
        rm -rf -- "$prefix"
        make -C "$build/src" install > "$build/install.log" 2>&1
        printf '%s\n' "$stamp" > "$prefix/.stamp"
    } >&2
fi
echo "$prefix"
