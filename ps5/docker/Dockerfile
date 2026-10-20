# syntax=docker/dockerfile:1
#
# Chronicle Two for the PlayStation 5 - the build environment, as a container.
#
#   ps5/tools/docker.sh                 build the image (once), then ps5/tools/build.sh in it
#   ps5/tools/docker.sh <command...>    any other command, in the repository's folder
#
# Arch Linux (PS5_Vulkan's supported host) with LLVM, Rust (nightly with rust-src for -Zbuild-std,
# and 1.99.0, Kazarov's pin) and the PS5 stack beside where the repository is mounted:
#
#   /ps5/PS5_PayloadSDK   the payload SDK fork (ps5/tools/setup-sdk.sh exports its pinned revision)
#   /ps5/PS5_Mesa         the Mesa fork RADV is built from
#   /ps5/PS5_Vulkan       RADV's release archive, ps5-native-tool and libc.prx, built here
#   /ps5/ps5-chronicletwo this repository, bind-mounted by docker.sh
#
# The official Arch image is x86-64 only: on an arm64 host (Apple Silicon) it runs emulated, which is
# slower but needs nothing else.
#
# SPDX-License-Identifier: MIT
FROM --platform=linux/amd64 archlinux:latest

RUN pacman -Syu --noconfirm --needed \
        base-devel clang llvm lld libclc spirv-llvm-translator spirv-headers \
        python python-pip python-mako python-markupsafe python-ply python-packaging python-yaml \
        git curl wget unzip tar rsync pkgconf cmake ninja meson glslang nasm ccache bison flex \
        rustup sdl3 vulkan-headers vulkan-icd-loader \
    && pacman -Scc --noconfirm

ENV RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo PATH=/opt/cargo/bin:$PATH PS5_CLANG=/usr/bin/clang
RUN rustup toolchain install nightly --profile minimal --component rust-src \
    && rustup toolchain install 1.99.0 --profile minimal \
    && rustup default 1.99.0 \
    && clang --version | head -1 && cargo +nightly --version

# The PS5 stack. PS5_PayloadSDK and PS5_Mesa are full clones: setup-sdk.sh and build-radv.sh
# export pinned revisions from them with git archive.
ARG PS5_VULKAN_REVISION=f410e67a0241b3e8edcdbcd2a9b285dfc4a412ed
WORKDIR /ps5
RUN git clone https://github.com/mihawk-99/PS5_PayloadSDK \
    && git clone https://github.com/mihawk-99/PS5_Mesa \
    && git clone https://github.com/mihawk-99/PS5_Vulkan \
    && git -C PS5_Vulkan checkout -q "$PS5_VULKAN_REVISION"

# RADV (release), the host packaging tool and libc.prx: what ps5/tools/link-title.sh links with.
# PS5_Vulkan keeps its scripts without the executable bit (its Makefile runs them through bash),
# so they are run the same way here.
RUN cd PS5_Vulkan \
    && (make doctor || true) \
    && make deps \
    && bash tools/build-radv.sh release \
    && make app \
    && ls -la .deps/native/radv-release/lib/libvulkan_radeon.ps5.a build/host/ps5-native-tool runtime/libc.prx

COPY entrypoint.sh /usr/local/bin/ps5-entrypoint
RUN chmod +x /usr/local/bin/ps5-entrypoint
WORKDIR /ps5/ps5-chronicletwo
ENTRYPOINT ["/usr/local/bin/ps5-entrypoint"]
CMD ["ps5/tools/build.sh"]
