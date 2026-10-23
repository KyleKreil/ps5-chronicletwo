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

# (DisableSandbox: pacman's download sandbox uses seccomp, which x86-64 emulation on Apple Silicon
# does not have: "error restricting syscalls via seccomp: 22")
RUN sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf \
    && pacman -Syu --noconfirm --needed \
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
# 252bf91 (PS5 Mesa 47e9eb6), not f410e67: f410e67 only moves to a newer Mesa for fragment shader
# barycentrics, which the game does not use, and radv-link.sh is the same in both.
ARG PS5_VULKAN_REVISION=252bf912a745e3566a93b69b098bdc8ec4048837
WORKDIR /ps5
RUN git clone https://github.com/mihawk-99/PS5_PayloadSDK \
    && git clone https://github.com/mihawk-99/PS5_Mesa \
    && git clone https://github.com/mihawk-99/PS5_Vulkan \
    && git -C PS5_Vulkan checkout -q "$PS5_VULKAN_REVISION"

# RADV (release): the slow part, in a layer of its own so later steps can change without redoing it.
# PS5_Vulkan keeps its scripts without the executable bit (its Makefile runs them through bash),
# so they are run the same way here.
RUN cd PS5_Vulkan \
    && (make doctor || true) \
    && make deps \
    && bash tools/build-radv.sh release \
    && ls -la .deps/native/radv-release/lib/libvulkan_radeon.ps5.a

# The host packaging tool and libc.prx, which ps5/tools/link-title.sh links and signs with. Not
# `make app`: that also links PS5_Vulkan's sample app, whose link at this revision leaves out the
# SDK's platform layer (undefined ps5_fp_ieee from app_crt.o), and the title here does not need it.
# The tool is compiled as PS5_Vulkan's tools/build.sh compiles it, without -Werror (a newer host
# clang may warn where clang 18 did not).
RUN cd PS5_Vulkan \
    && make runtime/libc.prx \
    && mkdir -p build/host \
    && zlib=$(find .deps/native/zlib/root -type f -name libz.a -print -quit) \
    && clang++ -std=c++20 -O2 -I .deps/native/zlib/root/usr/include \
        tooling/native/native_app_builder.cpp tooling/native/self_container.cpp \
        tooling/native/elf_object.cpp tooling/native/sce_module_writer.cpp \
        "$zlib" -o build/host/ps5-native-tool \
    && ls -la build/host/ps5-native-tool runtime/libc.prx

# Rust's FreeBSD target for nightly. The build rebuilds std with -Zbuild-std, but Corrosion refuses a
# target rustup does not list as installed. (Here, not with the toolchains: a change up there would
# redo the RADV layer.)
RUN rustup target add x86_64-unknown-freebsd --toolchain nightly

COPY entrypoint.sh /usr/local/bin/ps5-entrypoint
# (any CR a Windows checkout left in it would make its shebang "bash\r")
RUN sed -i 's/\r$//' /usr/local/bin/ps5-entrypoint && chmod +x /usr/local/bin/ps5-entrypoint
WORKDIR /ps5/ps5-chronicletwo
ENTRYPOINT ["/usr/local/bin/ps5-entrypoint"]
CMD ["ps5/tools/build.sh"]
