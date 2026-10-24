#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - upstream sources with the console's changes.
#
#   ps5/tools/setup-source.sh          apply ps5/patches/{chronicletwo,kazarov}.patch (idempotent;
#                                      older patches still applied are replaced, see below)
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

# Whether a patch is applied already, or applies to the files as they are
ready() {
    local dir=$1 patch=$2
    [[ -s $patch ]] || return 0
    git -C "$dir" apply --reverse --check "$patch" 2>/dev/null || git -C "$dir" apply --check "$patch" 2>/dev/null
}

# A pull that brings changed patches finds the old ones applied: what vendor/ has is kept in
# build/vendor-backup/, and vendor/ starts again from upstream at the pinned revision
if ! ready "$ct" "$root/ps5/patches/chronicletwo.patch" || ! ready "$kz" "$root/ps5/patches/kazarov.patch"; then
    backup="$root/build/vendor-backup"
    stamp=$(date +%Y%m%d-%H%M%S)
    mkdir -p "$backup"
    git -C "$ct" diff --no-color -- . ':(exclude)tools/kazarov' > "$backup/chronicletwo-$stamp.patch"
    git -C "$kz" diff --no-color -- . ':(exclude).cargo' > "$backup/kazarov-$stamp.patch"
    echo "setup-source.sh: vendor/ has older changes; kept in build/vendor-backup/*-$stamp.patch," \
        "starting again from upstream" >&2
    git -C "$kz" checkout -q -- .
    git -C "$ct" checkout -q -- .
    git -C "$root" submodule update --init --recursive -q vendor/ChronicleTwo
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
