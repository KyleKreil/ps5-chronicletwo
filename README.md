<div align="center">

<img src="ps5/sce_sys/icon0.png" alt="Chronicle Two" width="160">

# Chronicle Two for PS5

**An experimental PS5 homebrew port of [ChronicleTwo](https://github.com/TheMoonPeople/ChronicleTwo),
the Dark Chronicle / Dark Cloud 2 decompilation and its native port.**

![status](https://img.shields.io/badge/status-proof%20of%20concept-orange)
![upstream](https://img.shields.io/badge/upstream-d51e74b-blue)
![title](https://img.shields.io/badge/title%20ID-PPSA99420-purple)

</div>


## Contents

- [How it works](#how-it-works)
- [Status](#status)
- [Requirements](#requirements)
- [Building](#building)
- [Game data](#game-data)
- [Installing and running](#installing-and-running)
- [Working on the port](#working-on-the-port)
- [Troubleshooting](#troubleshooting)
- [Repository layout](#repository-layout)
- [Credits and licences](#credits-and-licences)

## How it works

Upstream ChronicleTwo is a native PC port: the PS2 game's decompiled code, running on SDL3, Vulkan and a
small Rust library. A PS5 is an x86-64 machine with a FreeBSD-based OS, so most of that code builds for
it unchanged. This repository supplies the parts that differ on the console:

```mermaid
flowchart TD
    A["ChronicleTwo (pinned submodule)<br/>decompiled game + PC port"] -->|"ps5/patches/*.patch"| B[Patched sources]
    B --> C["CMake + ps5/cmake/ps5-game.cmake"]
    D["SDL3 + console drivers<br/>(video, audio, DualSense)"] --> C
    E["RADV Vulkan driver via volk<br/>(PS5_Vulkan)"] --> C
    F["Rust library<br/>(x86_64-unknown-freebsd)"] --> C
    G["FFmpeg + libiconv<br/>(static, for the console)"] --> C
    C --> H["ps5/tools/link-title.sh"]
    H --> I["dist/PPSA99420/<br/>eboot.bin + sce_sys/"]
    J["Your PAL disc image"] -->|"extract-data.sh (dc2data)"| K["run/<br/>data.zip + data.json"]
    I --> L(["PS5: /data/homebrew/PPSA99420"])
    K --> L
```

| Piece | What the console needs instead |
| --- | --- |
| **Window, input, audio** | SDL3 with console video, audio and DualSense drivers (`ps5/sdl/`) |
| **Graphics** | Mesa's RADV driver linked into the app. It exposes one entry point, so every Vulkan call goes through [volk](https://github.com/zeux/volk). |
| **Rust code** | Cross-built for `x86_64-unknown-freebsd` with a rebuilt standard library. The desktop setup window is compiled out. |
| **Files** | `startup.c` points the game at `/app0` (the app's folder) for data, saves and settings. |
| **Packaging** | `link-title.sh` links everything and signs `eboot.bin`. |

## Status

| Step | State |
| --- | --- |
| Console layer, build scripts, patches | ✅ Written |
| Patches apply to upstream `d51e74b` | ✅ Checked |
| Host unit tests (`ps5/tests/run.sh`) | ✅ Passing |
| Configure and compile against the PS5 SDK | ✅ Builds |
| Link into `eboot.bin` | ✅ Links and signs |
| Boots on a console | ⏳ In progress: [start-up stages](#start-up-stages) |
| Goal: title screen | 🎯 |

Upstream's PC port is itself a work in progress: it supports the opening sections of the game, not a
full playthrough.

## Requirements

**To build:**
- Docker: Docker Desktop, OrbStack or Colima on a Mac; Docker Engine on Linux; Docker Desktop or WSL2 on Windows.
- About 30 GB of free disk space for the image, the RADV build and the game build.
- The build image is x86-64. On Apple Silicon it runs under emulation, which is slower; turning on
  Rosetta in Docker Desktop speeds it up.

**To run:**
- A PS5 on firmware that current homebrew enablers support.
- On the console:
  - [etaHEN](https://github.com/etaHEN/etaHEN), or an equivalent, to enable homebrew;
  - [ShadowMountPlus](https://github.com/drakmor/ShadowMountPlus), which shows folders in `/data/homebrew` as apps;
  - [ftpsrv](https://github.com/ps5-payload-dev/ftpsrv) on port 2121;
  - [klogsrv](https://github.com/ps5-payload-dev/klogsrv) on port 3232, for the console log.
- Your own **PAL** disc image of *Dark Chronicle*. Upstream builds the PAL release only.

## Building

```sh
git clone --recurse-submodules https://github.com/KyleKreil/ps5-chronicletwo
cd ps5-chronicletwo
ps5/tools/docker.sh
```

The first run builds the Docker image, then the game:
1. Arch Linux with LLVM and Rust.
2. The PS5 payload SDK, PS5_Mesa and PS5_Vulkan.
3. The RADV Vulkan driver. This is the slow part, and it only happens once.

After that, `ps5/tools/docker.sh` runs [`ps5/tools/build.sh`](ps5/tools/build.sh). It:
1. applies `ps5/patches/` to `vendor/ChronicleTwo`;
2. fetches and builds SDL3, volk, libiconv and FFmpeg for the console;
3. configures upstream's CMake with the PS5 toolchain;
4. compiles, and links the app into **`dist/PPSA99420/`**.

<details>
<summary>Building without Docker (Linux)</summary>

On Arch or CachyOS, put the PS5 stack beside this repository:

```text
~/ps5/
  PS5_PayloadSDK/     https://github.com/mihawk-99/PS5_PayloadSDK
  PS5_Mesa/           https://github.com/mihawk-99/PS5_Mesa
  PS5_Vulkan/         https://github.com/mihawk-99/PS5_Vulkan   (at 252bf91)
  ps5-chronicletwo/   this repository
```

Install the packages that [`ps5/docker/Dockerfile`](ps5/docker/Dockerfile) installs, then:

```sh
cd ~/ps5/PS5_Vulkan && make deps && tools/build-radv.sh release && make app
cd ~/ps5/ps5-chronicletwo && ps5/tools/build.sh
```

</details>

## Game data

The console has no setup window, so you extract the disc on your computer with upstream's own
extractor, `dc2data`. Put the image under `rom/`, which git ignores, and run:

```sh
ps5/tools/docker.sh ps5/tools/extract-data.sh "rom/Dark Chronicle (PAL).iso"
```

This writes `data.zip` and `data.json` to `run/`.

## Installing and running

Use your console's IP address in place of `192.168.1.50`:

```sh
export PS5_HOST=192.168.1.50
ps5/tools/docker.sh python3 ps5/tools/console-files.py data   # run/ → the app folder (once)
ps5/tools/docker.sh ps5/tools/deploy.sh                        # dist/PPSA99420/ → the console
ps5/tools/docker.sh ps5/tools/run.sh                           # launch it and follow the console log
```

On the console, the app folder ends up like this:

```text
/data/homebrew/PPSA99420/
  eboot.bin, sce_sys/, sce_module/    the app
  glyphs/, scripts/                   button art, Luau scripts
  data.zip, data.json                 your extracted game data
  userdata/                           saves, settings, logs (created on first start)
  env.txt                             optional: NAME=value lines, e.g. DC2_LOG=debug
```

### Start-up stages

The title stops cleanly after one stage of its start-up, the one `env.txt` names with
`PS5_STAGE=<stage>`. Without it, the title stops after `boot`, so a launch with nothing set never
reaches the GPU.

| `PS5_STAGE=` | Runs up to | GPU |
| --- | --- | --- |
| `boot` (default) | the start-up: klog, `userdata/` | no |
| `data` | `data.zip` and `data.json` opened and checked | no |
| `window` | SDL's window and the pad | no |
| `vulkan` | RADV's instance and device, before any GPU work | device only |
| `frame` | the first frame | yes |
| `full` | the game | yes |

Each stage reached is a line in the console log and in `userdata/stage.log`, which is written
straight to disk, and so is each step between stages. Past `boot`, the title also logs its memory
once a second (heap, free direct and flexible memory, last step) and closes itself after
`PS5_DEADLINE` seconds: 8 by default, none with `PS5_STAGE=full` unless `PS5_DEADLINE` is set.

## Working on the port

Upstream is pinned as a submodule and never forked. The console's changes to it live in two patch files:

| Patch | Applies to |
| --- | --- |
| `ps5/patches/chronicletwo.patch` | `vendor/ChronicleTwo` |
| `ps5/patches/kazarov.patch` | `vendor/ChronicleTwo/tools/kazarov` (upstream's build system and shared runtime) |

To change upstream code:

```sh
ps5/tools/setup-source.sh          # apply the patches (build.sh does this too)
# edit files under vendor/ChronicleTwo, guarded with #ifdef __PROSPERO__
ps5/tools/setup-source.sh --save   # write your edits back into the patches
ps5/tools/docker.sh bash           # a shell in the build environment
```

Host tests for the console layer's pure logic: `bash ps5/tests/run.sh`

## Troubleshooting

| Symptom | Where to look |
| --- | --- |
| Configure fails | `build/game/configure.log`. Inside Docker it is at `/ps5/build/game/configure.log`, in the `ps5-chronicletwo-build` volume. |
| `imports that no module a title loads exports: …` | Each name needs a stub in `ps5/src/shims.c` and an entry in the `shims=(…)` list in `ps5/tools/link-title.sh`. |
| `<header> not found`, or Linux-only code | Add an `#elif defined(__PROSPERO__)` branch in `vendor/`, then run `setup-source.sh --save`. |
| The app opens and closes immediately | Expected without `PS5_STAGE`: it stops after `boot` ([Start-up stages](#start-up-stages)). Otherwise `userdata/stage.log` shows the last stage reached; at `data`, check `data.json` and `data.zip` in the app folder. |
| The renderer lists missing Vulkan features | It names each one. Relax those requirements in `kazarov.patch` (`src/cpp/gfx/requirements.cpp`). |
| It hangs at start-up | A thread may never have been created, because thread stacks use the console's small memory budget. Use smaller stacks. |

## Repository layout

```text
ps5/
  cmake/ps5-game.cmake    what the console adds to upstream's CMake (SDL3, Vulkan, Rust target, link)
  cpptrace/               a stand-in for cpptrace, which does not build for the console
  docker/                 the build environment (Dockerfile, entry point)
  patches/                chronicletwo.patch, kazarov.patch, sdl.patch
  rust/                   Cargo config, compiler wrappers, libc compatibility for Rust's std
  sce_sys/                app identity (param.json) and icon
  sdl/                    SDL3 video, audio and joystick drivers for the console
  src/                    start-up, platform layer, libc shims, volk
  tests/                  host tests
  tools/                  build, setup, link, data, deploy and run scripts
vendor/ChronicleTwo/      upstream (submodule, pinned)
LICENSES/                 licence texts of the code this repository includes
```

## Credits and licences

- **[ChronicleTwo](https://github.com/TheMoonPeople/ChronicleTwo)** by TheMoonPeople: the decompilation,
  the native port, and the icon used here. It has no licence file; its build system, Kazarov, is MIT.
- **[PS5_Vulkan](https://github.com/mihawk-99/PS5_Vulkan)**, **[PS5_Mesa](https://github.com/mihawk-99/PS5_Mesa)**
  and **[PS5_PayloadSDK](https://github.com/mihawk-99/PS5_PayloadSDK)** by Mihawk: RADV on the PS5, the link
  recipe, the packaging tools and the platform layer.
- **[ps5-payload-dev/sdk](https://github.com/ps5-payload-dev/sdk)**: the payload SDK.
- **[rlx](https://github.com/MIT-RLX/rlx)**'s `rlx-ps5`: the recipe for Rust's standard library on the console.
- **[rpcs3-PS5](https://github.com/lavavex/rpcs3-PS5)**: the FFmpeg and libiconv build scripts.
- **[SDL](https://github.com/libsdl-org/SDL)**, **[volk](https://github.com/zeux/volk)**,
  **[FFmpeg](https://ffmpeg.org)** (LGPL build) and **[GNU libiconv](https://www.gnu.org/software/libiconv/)**.

Each source file names its licence (MIT, Zlib, GPL-3.0-or-later, MIT OR Apache-2.0, or
Apache-2.0 WITH LLVM-exception), and the texts
are in [`LICENSES/`](LICENSES). Not affiliated with Sony, Level-5 or the ChronicleTwo project.
