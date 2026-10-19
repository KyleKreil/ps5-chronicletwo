#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - upstream sources with the console's changes.
#
#   ps5/tools/setup-source.sh          apply ps5/patches/{chronicletwo,kazarov}.patch (idempotent)
#   ps5/tools/setup-source.sh --save   write the current vendor/ changes back into the patches
#
# vendor/ChronicleTwo is upstream at a pinned revision, and tools/kazarov its own submodule. What the
# console needs changed in them is kept as two patches, not as forks.
# ps5/rust/cargo-config.toml is copied to tools/kazarov/.cargo/config.toml, where Cargo finds it.
#
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
ct="$root/vendor/ChronicleTwo"
kz="$ct/tools/kazarov"
[[ -f $kz/Cargo.toml ]] || git -C "$root" submodule update --init --recursive vendor/ChronicleTwo

if [[ ${1:-} == --save ]]; then
    git -C "$ct" diff --no-color -- . ':(exclude)tools/kazarov' > "$root/ps5/patches/chronicletwo.patch"
    git -C "$kz" diff --no-color -- . ':(exclude).cargo' > "$root/ps5/patches/kazarov.patch"
    echo "setup-source.sh: saved chronicletwo.patch ($(wc -l < "$root/ps5/patches/chronicletwo.patch") lines)," \
        "kazarov.patch ($(wc -l < "$root/ps5/patches/kazarov.patch") lines)" >&2
    exit 0
fi

apply() {
    local dir=$1 patch=$2
    [[ -s $patch ]] || return 0
    if git -C "$dir" apply --reverse --check "$patch" 2>/dev/null; then
        return 0 # applied already
    fi
    git -C "$dir" apply --check "$patch" || {
        echo "setup-source.sh: ${patch##*/} does not apply to $dir (a different upstream revision?)" >&2
        exit 2
    }
    git -C "$dir" apply --whitespace=nowarn "$patch"
    echo "setup-source.sh: applied ${patch##*/}" >&2
}
apply "$ct" "$root/ps5/patches/chronicletwo.patch"
apply "$kz" "$root/ps5/patches/kazarov.patch"
mkdir -p "$kz/.cargo"
cp "$root/ps5/rust/cargo-config.toml" "$kz/.cargo/config.toml"
# ... and kept out of Kazarov's git status
exclude=$(git -C "$kz" rev-parse --git-path info/exclude)
[[ $exclude == /* ]] || exclude="$kz/$exclude"
grep -qx '/.cargo/' "$exclude" 2>/dev/null || { mkdir -p "$(dirname "$exclude")"; echo '/.cargo/' >> "$exclude"; }
