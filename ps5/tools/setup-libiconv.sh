#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - GNU libiconv 1.18 for the console, static; prints its prefix.
#
#   ps5/tools/setup-libiconv.sh   build into .deps/libiconv-ps5 (lib/libiconv.a, include/iconv.h)
#
# The console's libc has no iconv, and the port links Iconv::Iconv off Windows (port/CMakeLists.txt)
# for the game's Shift-JIS text. Adapted from lavavex/rpcs3-PS5's tools/build-libiconv.sh (15a751b;
# itself from mihawk-99's PS5_RetroArch), which builds the release from its signed source tarball.
#
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
version=1.18
digest=3b08f5f4f9b4eb82f151a7040bfd6fe6c6fb922efe4b1659c66ea933276965e8
prefix="$root/.deps/libiconv-ps5"
stamp="$version $(sha256sum "$0" | cut -c1-64)"
if [[ ! -f $prefix/.stamp || $(<"$prefix/.stamp") != "$stamp" ]]; then
    {
        sdk=$(bash "$root/ps5/tools/setup-sdk.sh")
        export PS5_PAYLOAD_SDK="$sdk" PS5_CLANG=${PS5_CLANG:-$(command -v clang)}
        archive="$root/.deps/downloads/libiconv-$version.tar.gz"
        mkdir -p "$root/.deps/downloads"
        [[ -f $archive ]] || curl --fail --location --retry 3 \
            "https://mirrors.kernel.org/gnu/libiconv/libiconv-$version.tar.gz" -o "$archive"
        printf '%s  %s\n' "$digest" "$archive" | sha256sum --check --status || {
            echo "libiconv archive digest mismatch" >&2; exit 1; }
        build="$root/build/libiconv-ps5"
        rm -rf -- "$build"; mkdir -p "$build/src"
        tar -xzf "$archive" -C "$build/src" --strip-components=1
        echo "==> [libiconv] configuring $version"
        (cd "$build/src" && ./configure --prefix="$prefix" --host=x86_64-unknown-freebsd14 \
            CC="$sdk/bin/prospero-clang" AR="$sdk/bin/prospero-ar" RANLIB="$sdk/bin/prospero-ranlib" \
            CFLAGS="-O2 -march=znver2 -fPIC" \
            --enable-static --disable-shared --disable-nls --disable-dependency-tracking \
            > "$build/configure.log" 2>&1) ||
            { tail -30 "$build/configure.log" >&2; tail -40 "$build/src/config.log" >&2; exit 1; }
        echo "==> [libiconv] building"
        # libcharset first: the library includes its localcharset.h, which the top-level Makefile
        # copies into lib/ (rpcs3-PS5's finding)
        make -C "$build/src/libcharset" -j"${JOBS:-$(nproc)}" > "$build/make.log" 2>&1 &&
            make -C "$build/src" lib/localcharset.h >> "$build/make.log" 2>&1 &&
            make -C "$build/src/lib" -j"${JOBS:-$(nproc)}" >> "$build/make.log" 2>&1 ||
            { tail -30 "$build/make.log" >&2; exit 1; }
        rm -rf -- "$prefix"; mkdir -p "$prefix/lib" "$prefix/include"
        cp "$build/src/lib/.libs/libiconv.a" "$prefix/lib/"
        cp "$build/src/include/iconv.h.inst" "$prefix/include/iconv.h"
        printf '%s\n' "$stamp" > "$prefix/.stamp"
    } >&2
fi
echo "$prefix"
