#!/usr/bin/env bash
# Chronicle Two for the PlayStation 5 - run a build step in the build container (ps5/docker).
#
#   ps5/tools/docker.sh                          ps5/tools/build.sh
#   ps5/tools/docker.sh ps5/tools/build.sh ct_port
#   ps5/tools/docker.sh ps5/tools/extract-data.sh "rom/Dark Chronicle (PAL).iso"
#   PS5_HOST=192.168.1.50 ps5/tools/docker.sh ps5/tools/deploy.sh
#   ps5/tools/docker.sh bash                     a shell
#   ps5/tools/docker.sh --rebuild [command...]   rebuild the image first
#
# Needs Docker (Docker Desktop, OrbStack or Colima on a Mac). The repository is mounted at
# /ps5/ps5-chronicletwo, so dist/, run/ and .deps/ appear here; the game's build tree lives in the
# volume ps5-chronicletwo-build instead (a bind mount is several times slower to build in).
# Files the container writes are owned by root on a Linux host.
#
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
image=${PS5_DOCKER_IMAGE:-ps5-chronicletwo-build}
if [[ ${1:-} == --rebuild ]]; then
    shift
    docker build --platform linux/amd64 -t "$image" "$root/ps5/docker"
elif ! docker image inspect "$image" > /dev/null 2>&1; then
    docker build --platform linux/amd64 -t "$image" "$root/ps5/docker"
fi
tty=()
[[ -t 0 && -t 1 ]] && tty=(-it)
exec docker run --rm ${tty[@]+"${tty[@]}"} --platform linux/amd64 \
    -v "$root:/ps5/ps5-chronicletwo" \
    -v ps5-chronicletwo-build:/ps5/build \
    -e PS5_BUILD_DIR=/ps5/build/game -e PS5_HOST_BUILD_DIR=/ps5/build/host \
    -e PS5_HOST="${PS5_HOST:-}" -e JOBS \
    "$image" "${@:-ps5/tools/build.sh}"
