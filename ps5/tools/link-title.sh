#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - link the title and package its folder.
#
#   link-title.sh BUILD_DIR PS5_VULKAN_DIR SDK OBJECT...
#
# Run by the build (ps5/cmake/ps5-game.cmake) once the objects are compiled. The link
# is PS5_Vulkan's: its RADV release archive (RADV, ACO, NIR and Mesa's runtime,
# built from PS5_Mesa), its link recipe (tools/radv-link.sh: the platform layer
# of this title's SDK pin, the heap and thread wraps, the libc names bound to ps5_*),
# its CRT, its native tool (ELF -> the console's fake SELF) and its libc.prx,
# as its CTS title links them. The title folder, dist/<TITLE_ID>/, gets the
# signed eboot.bin, sce_sys/ and the licences. OBJECT may be an archive.
# PS5_DIST_DIR is where the title folder goes instead of dist/ (the builder kit).
#
# Copyright (C) 2026 Mihawk
# SPDX-License-Identifier: MIT

set -euo pipefail
[[ -n ${LINK_TRACE:-} ]] && set -x

work=$1 vulkan=$2 sdk=$3
shift 3
# CMake's link line for the game arrives as it would go to the compiler driver:
# -Xlinker only introduces a linker argument there
objects=()
for argument in "$@"; do
    case $argument in
    # ... and its groups go: the link below makes one group of everything
    -Xlinker | --start-group | --end-group) ;;
    # zlib is in the RADV archive already (Mesa's own, for its shader cache), whole:
    # the game's copy would define every name twice
    */libz.a) ;;
    # Chronicle Two: the host system libraries Corrosion adds for Rust's std (-lgcc_s, -lrt,
    # -lexecinfo, ...) and -pthread: the console has none of them; the SDK's modules (below) and
    # libunwind stand in
    -l* | -pthread) ;;
    # Chronicle Two: Rust's std is built against FreeBSD 12's stat and dirent; the console's libc is
    # FreeBSD 11's. Those five names are renamed to ps5rs_<name> (ps5/rust/compat.c) in the Rust
    # archive alone: an ld --wrap (rlx-ps5's way) would also catch the C++ code's FreeBSD 11 calls
    */libkazarov_core.a) objects+=("@rust:$argument") ;;
    *) objects+=("$argument") ;;
    esac
done
ps5=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
root=$(dirname "$ps5")
archive=${RADV_ARCHIVE:-$vulkan/.deps/native/radv-release/lib/libvulkan_radeon.ps5.a}
export PS5_CLANG=${PS5_CLANG:-$(command -v clang || true)}
tool="$vulkan/build/host/ps5-native-tool"
native="$vulkan/tooling/native"
param="$ps5/sce_sys/param.json"

for file in "$archive" "$tool" "$param" "$sdk/bin/prospero-lld" "$vulkan/tools/radv-link.sh" \
        "$vulkan/runtime/libc.prx"; do
    [[ -e $file ]] || { echo "missing: $file" >&2; exit 2; }
done
mkdir -p "$work/link/obj" "$work/link/stubs"
cc() { PS5_PAYLOAD_SDK="$sdk" sh "$vulkan/tooling/prospero-clang18" "$@"; }

# Chronicle Two: the Rust archive, with stat, lstat, fstat, fstatat and readdir renamed
objcopy=$sdk/bin/llvm-objcopy
[[ -x $objcopy ]] || objcopy=$(command -v llvm-objcopy)
for index in "${!objects[@]}"; do
    [[ ${objects[$index]} == @rust:* ]] || continue
    rust_archive=${objects[$index]#@rust:}
    renamed="$work/link/libkazarov_core.ps5.a"
    "$objcopy" --redefine-sym stat=ps5rs_stat --redefine-sym lstat=ps5rs_lstat \
        --redefine-sym fstat=ps5rs_fstat --redefine-sym fstatat=ps5rs_fstatat \
        --redefine-sym readdir=ps5rs_readdir "$rust_archive" "$renamed"
    objects[$index]=$renamed
done

# The CRT, as in
# PS5_Vulkan's CTS title.
cc -std=c++20 -O2 -fno-exceptions -fno-rtti -c "$native/app_crt.cpp" -o "$work/link/obj/app_crt.o"
# RADV calls AGC, which the SDK has no stubs for: these name its imports.
stub() {
    local library=$1 source=$2
    cc -std=c11 -O2 -fPIC -c "$vulkan/$source" -o "$work/link/obj/${library}_stub.o"
    "$sdk/bin/prospero-lld" --shared -soname "${library}.prx" \
        -o "$work/link/stubs/${library}.so" "$work/link/obj/${library}_stub.o"
}
stub libSceAgc vendor/ps5/sdk/stubs/agc_canary_link_stub.c
stub libSceAgcDriver vendor/ps5/sdk/stubs/agc_driver_canary_link_stub.c

# shellcheck source=/dev/null
source "$vulkan/tools/radv-link.sh"
radv_link_recipe "$vulkan" "$sdk" "$archive" || exit 2
# localeconv in the C locale, '.' the decimal point (the console's gives none, and
# tinygltf's JSON parser then read 0.62 as 0): the platform layer's since SDK fork
# 6b63a2a (tools/setup-sdk.sh's pin is never older), bound by PS5_Vulkan's recipe
# since its 6a6dfa6. With an older recipe the title binds it here, kept local as
# the recipe keeps its bound names. The symbol listing is read whole before it
# is searched: piped into grep -q under pipefail, llvm-nm's SIGPIPE made the
# found symbol a miss about half the time once the archive grew (SDK 611893f).
platform_has_localeconv=false
grep -q " T ps5_localeconv$" <<<"$("$sdk/bin/llvm-nm" --defined-only "$sdk/target/lib/libps5platform.a" 2>/dev/null)" &&
    platform_has_localeconv=true
if $platform_has_localeconv && [[ " ${radv_link_flags[*]} " != *" --defsym=localeconv=ps5_localeconv "* ]]; then
    printf '{\n    local:\n        localeconv;\n};\n' > "$work/link/localeconv-local.map"
    radv_link_flags+=(--defsym=localeconv=ps5_localeconv --version-script "$work/link/localeconv-local.map")
fi
# std::jthread and std::stop_token are libc++'s experimental library in the SDK's LLVM 18
experimental=()
[[ -f $sdk/target/lib/libc++experimental.a ]] && experimental=("$sdk/target/lib/libc++experimental.a")
# Chronicle Two: the game throws, so the C++ runtime is named here rather than left to RADV's ACO
# reaching it through PS5_Vulkan's recipe
cxxrt=("$sdk/target/lib/libc++.a" "$sdk/target/lib/libc++abi.a" "$sdk/target/lib/libunwind.a")
# libc names no module a title loads exports, which the libraries linked in
# call: ps5/src/shims.c answers each as ps5dl_<name>, kept local like the
# recipe's own bound names
shims=(isatty getresuid getresgid dl_iterate_phdr fchown chown lchown linkat chroot fork vfork setsid setpgid pathconf
    getnameinfo gai_strerror lstat tmpfile clock_gettime)
# (and the game's rand and srand, the PS2's generator: libc's stubs define the same names, so lld
# would export them, and ps5-native-tool cannot publish exports)
{ printf '{\n    local:\n'; printf '        %s;\n' "${shims[@]}" rand srand; printf '};\n'; } > "$work/link/shims-local.map"
for name in "${shims[@]}"; do
    radv_link_flags+=("--defsym=$name=ps5dl_$name")
done
radv_link_flags+=(--version-script "$work/link/shims-local.map")
# Emulated TLS from the SDK's own libc (its emutls.o, built for the console's pthread types), linked
# as an object so that it comes first: otherwise the link takes __emutls_get_address from the host
# clang's Linux compiler-rt, whose bookkeeping uses Linux's pthread sizes and overwrote the heap
# (dlmalloc's own checks then aborted in tmalloc_small)
mkdir -p "$work/link/emutls"
(cd "$work/link/emutls" && "$sdk/bin/llvm-ar" x "$sdk/target/lib/libc.a" emutls.o)
# (--trace-symbol: which file gives the emulated TLS, to confirm it is that one)
"$sdk/bin/prospero-lld" "${radv_linker_script[@]}" --eh-frame-hdr "${radv_link_flags[@]}" \
    --trace-symbol=__emutls_get_address \
    --version-script "$native/app-symbols.map" --exclude-libs=ALL \
    -e _start -o "$work/link/llvm-pie.elf" \
    "$work/link/obj/app_crt.o" "$work/link/emutls/emutls.o" --start-group "${objects[@]}" "${experimental[@]}" "${cxxrt[@]}" --end-group \
    "$work/link/stubs/libSceAgc.so" "$work/link/stubs/libSceAgcDriver.so" \
    "${radv_link_inputs[@]}" \
    --as-needed "$sdk"/target/lib/*.so
# PLT imports: ps5-native-tool at PS5_Vulkan 252bf91 writes .got, not .got.plt, as DT_PLTGOT, which
# can bind imports wrongly. Reported, not refused.
readelf="$sdk/bin/llvm-readelf"
[[ -x $readelf ]] || readelf=llvm-readelf
echo "link-title.sh: PLT relocations: $("$readelf" -d "$work/link/llvm-pie.elf" |
    awk '/PLTRELSZ/ { print $3; found = 1 } END { if (!found) print "none" }')"
# A title whose localeconv is still the console's reads every glTF fraction as 0
# (black materials, models scaled to nothing): refuse it here, not on the console
if $platform_has_localeconv &&
        grep -q " U localeconv$" <<<"$("$sdk/bin/llvm-nm" "$work/link/llvm-pie.elf" 2>/dev/null)"; then
    echo "link-title.sh: localeconv is not bound to the platform layer's ps5_localeconv" >&2
    exit 1
fi
# A title loads neither libkernel_sys's exports nor libScePosixForWebKit's: an
# import only their stubs define links, and is null at run time, so its first call
# jumps to address 0 (PS5_RetroArch's strcasestr did; RADV imports readlink and
# mkstemp). PS5_Vulkan's recipe binds those the platform layer has: refuse a
# title that still imports one, here rather than on the console.
null_imports=$(comm -23 \
    <("$sdk/bin/llvm-nm" -D --undefined-only "$work/link/llvm-pie.elf" |
        awk '$1 == "U" { sub(/@.*/, "", $2); print $2 }' | sort -u) \
    <(for library in "$sdk"/target/lib/*.so "$work/link/stubs/libSceAgc.so" "$work/link/stubs/libSceAgcDriver.so"; do
        [[ ${library##*/} == libkernel_sys.so || ${library##*/} == libScePosixForWebKit.so ]] && continue
        "$sdk/bin/llvm-nm" -D --defined-only "$library" 2>/dev/null | awk '{ print $NF }'
    done | sort -u))
if [[ -n $null_imports ]]; then
    echo "link-title.sh: imports that no module a title loads exports (null at run time): ${null_imports//$'\n'/ }" >&2
    echo "link-title.sh: bind them to the platform layer (PS5_Vulkan's tools/radv-link.sh)" >&2
    exit 1
fi
"$tool" link --in "$work/link/llvm-pie.elf" --out "$work/eboot.elf.new" \
    --stub-dir "$sdk/target/lib" --stub "$work/link/stubs/libSceAgc.so" \
    --stub "$work/link/stubs/libSceAgcDriver.so" --module-sdk 0x02000009 \
    --companion-sdk 0x08050001 --file-name eboot.elf

# The title folder
title_id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["titleId"])' "$param")
app="${PS5_DIST_DIR:-$root/dist}/$title_id"
mkdir -p "$app/sce_sys" "$app/sce_module"
"$tool" self --sign --in "$work/eboot.elf.new" --out "$app/eboot.bin" --magic 0x1D3D154F
"$tool" self --inspect --file "$app/eboot.bin" > /dev/null
cp "$param" "$app/sce_sys/param.json"
for asset in icon0.png pic0.dds pic1.dds snd0.at9; do
    [[ -f $ps5/sce_sys/$asset ]] && cp "$ps5/sce_sys/$asset" "$app/sce_sys/$asset"
done
(cd "$vulkan/runtime" && sha256sum --check --strict --quiet libc.prx.sha256)
cp "$vulkan/runtime/libc.prx" "$app/sce_module/libc.prx"
mv "$work/eboot.elf.new" "$work/eboot.elf"
# The linked ELF of the title last packaged, for tools/run.sh to symbolise a crash with
# (the game's build tree may be on the VM's own disk)
mkdir -p "$root/build"
cp "$work/link/llvm-pie.elf" "$root/build/last-title.elf"
# ... and its function names beside eboot.bin, which its own crash reports name frames from
# (ps5/src/report.c): "<hex address> <name>", in address order
"$sdk/bin/llvm-nm" --defined-only --numeric-sort --demangle "$work/link/llvm-pie.elf" |
    awk '$2 ~ /^[TtWw]$/ { address = $1; $1 = ""; $2 = ""; sub(/^ +/, ""); print address " " $0 }' \
    > "$app/symbols.txt"
archive_revision=$(sed -n 's/^revision: //p' "$(dirname "$(dirname "$archive")")/PROVENANCE.txt" 2>/dev/null || true)
printf '==> %s: %s (eboot.bin %s bytes; RADV %s)\n' "$title_id" "$app" \
    "$(stat -c %s "$app/eboot.bin")" "${archive_revision:0:11}"
# The licences beside eboot.bin
mkdir -p "$app/licenses"
cp "$vulkan/LICENSE" "$app/licenses/PS5_Vulkan-LICENSE.txt"
cp "$root/vendor/ChronicleTwo/tools/kazarov/LICENSE" "$app/licenses/Kazarov-LICENSE.txt"
# Chronicle Two: the button symbols, which the game loads from glyphs/ beside the executable
# (port/CMakeLists.txt copies them into the build tree),
# and the Luau scripts from scripts/ (port/cmake/luau.cmake; port/src/luau_runtime.cpp looks
# beside the game root, which is /app0, and beside the executable)
for folder in glyphs scripts; do
    if [[ -d $work/$folder ]]; then
        rm -rf -- "${app:?}/$folder"
        cp -r "$work/$folder" "$app/$folder"
    fi
done
