#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - run a build step in the build container (ps5/docker).
#
#   ps5/tools/docker.sh                          ps5/tools/build.sh
#   ps5/tools/docker.sh ps5/tools/build.sh ct_port
#   ps5/tools/docker.sh ps5/tools/extract-data.sh "rom/Dark Chronicle (PAL).iso"
#   PS5_HOST=192.168.1.50 ps5/tools/docker.sh ps5/tools/deploy.sh
#   ps5/tools/docker.sh bash                     a shell
#
# Needs Docker (Docker Desktop, OrbStack or Colima on a Mac; Docker Desktop with Git Bash or WSL2 on
# Windows). The repository is mounted at
# /ps5/ps5-chronicletwo, so dist/, run/ and .deps/ appear here; the game's build tree lives in the
# volume ps5-chronicletwo-build instead (a bind mount is several times slower to build in).
# Files the container writes are owned by root on a Linux host.
#
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
image=${PS5_DOCKER_IMAGE:-ps5-chronicletwo-build}

# Git Bash (MSYS) on Windows rewrites every argument that looks like a Unix path before docker.exe
# sees it (the bind mount, PS5_BUILD_DIR=/ps5/..., the build context), which leaves the repository
# unmounted in the container. Turn that off and give Docker a Windows path for the repository.
host_root=$root
case $(uname -s) in
MINGW* | MSYS* | CYGWIN*)
    export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
    host_root=$(cygpath -m "$root")
    ;;
esac

# Always built: with Docker's cache this takes a moment when nothing changed, and the image can
# never fall behind ps5/docker/ (--rebuild is still accepted, and does the same)
[[ ${1:-} == --rebuild ]] && shift
docker build --platform linux/amd64 -t "$image" "$host_root/ps5/docker"
tty=()
[[ -t 0 && -t 1 ]] && tty=(-it)
exec docker run --rm ${tty[@]+"${tty[@]}"} --platform linux/amd64 \
    -v "$host_root:/ps5/ps5-chronicletwo" \
    -v ps5-chronicletwo-build:/ps5/build \
    -e PS5_BUILD_DIR=/ps5/build/game -e PS5_HOST_BUILD_DIR=/ps5/build/host \
    -e PS5_HOST="${PS5_HOST:-}" -e JOBS \
    "$image" "${@:-ps5/tools/build.sh}"
