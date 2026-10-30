<div align="center">

<img src="ps5/sce_sys/icon0.png" alt="Chronicle Two" width="160">

# Chronicle Two for PS5

**An experimental PS5 homebrew port of [ChronicleTwo](https://github.com/TheMoonPeople/ChronicleTwo),
the Dark Chronicle / Dark Cloud 2 decompilation and its native port.**

![status](https://img.shields.io/badge/status-playable%20proof%20of%20concept-yellowgreen)
![upstream](https://img.shields.io/badge/upstream-d51e74b-blue)
![title](https://img.shields.io/badge/title%20ID-PPSA99765-purple)

</div>

## Contents

- [How it works](#how-it-works)
- [Status](#status)
- [Requirements](#requirements)
- [Building](#building)
- [Game data](#game-data)
- [Installing and running](#installing-and-running)
- [Logs and crash reports](#logs-and-crash-reports)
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
    H --> I["dist/PPSA99765/<br/>eboot.bin, symbols.txt, sce_sys/ ..."]
    J["Your PAL disc image"] -->|"extract-data.sh (dc2data)"| K["run/<br/>data.zip + data.json"]
    I --> L(["PS5: /data/homebrew/PPSA99765"])
    K --> L
```

| Piece | What the console needs instead |
| --- | --- |
| **Window, input, audio** | SDL3 with console video, audio and DualSense drivers (`ps5/sdl/`) |
| **Graphics** | Mesa's RADV driver linked into the app. It exposes one entry point, so every Vulkan call goes through [volk](https://github.com/zeux/volk). Robust buffer and image access are on. |
| **Rust code** | Cross-built for `x86_64-unknown-freebsd` with a rebuilt standard library. The desktop setup window is compiled out. |
| **Game data** | `data.zip` is read with plain file reads: mapping it into memory would pin all ~3.8 GB of it and stall the console. |
| **PS2 threads** | The game's PS2 threads are fibers. On the console they switch with a small switch of our own: the console's `ucontext` calls corrupted the heap. |
| **Thread-local storage** | Our own build of compiler-rt's emulated TLS (`ps5/src/emutls.c`), with the console's types. |
| **Files** | `startup.c` points the game at `/app0` (the app's folder) for data, saves and settings. |
| **Packaging** | `link-title.sh` links everything, signs `eboot.bin` and writes `symbols.txt` for crash reports. |

## Status

| Step | State |
| --- | --- |
| Builds and links (Docker on Windows and on Apple Silicon) | ✅ |
| Boots, loads the game data, reaches the title screen and menus | ✅ |
| Plays (graphics, sound, DualSense) | ✅ The opening of the game, as far as it has been played |
| Saving | ✅ Autosave and save slots |

Upstream's PC port is itself a work in progress: it supports the opening sections of the game, not a
full playthrough. Known rough edges on the console:

- Indexing `data.zip` takes about 15 seconds at every start.
- Only the PAL release is supported (upstream's limit).

## Requirements

**To build:**
- Docker:
  - **Windows:** Docker Desktop, with the commands below run from Git Bash.
  - **Mac:** Docker Desktop or OrbStack. On Apple Silicon the x86-64 image runs under emulation, which
    is slower but works.
  - **Linux:** Docker Engine.
- About 30 GB of free disk space for the image, the RADV build and the game build.
- A network that does not inspect HTTPS while the image builds. A VPN or a security proxy that does
  (Cloudflare WARP, Zscaler and the like) makes every download fail with `self-signed certificate`:
  turn it off for the first build.

**To run:**
- A jailbroken PS5 with:
  - [etaHEN](https://github.com/etaHEN/etaHEN), or an equivalent, to enable homebrew;
  - [ShadowMountPlus](https://github.com/drakmor/ShadowMountPlus), which shows folders in `/data/homebrew` as apps;
  - an FTP server such as [ftpsrv](https://github.com/ps5-payload-dev/ftpsrv) (port 2121);
  - [klogsrv](https://github.com/ps5-payload-dev/klogsrv) (port 3232), to read the console log.
- Your own **PAL** disc image of *Dark Chronicle* (the European release). Upstream supports PAL only.

## Building

```sh
git clone --recurse-submodules https://github.com/KyleKreil/ps5-chronicletwo
cd ps5-chronicletwo
ps5/tools/docker.sh 2>&1 | tee build.log
```

The first run builds the Docker image (Arch Linux with LLVM and Rust, the PS5 payload SDK, PS5_Mesa,
PS5_Vulkan and the RADV driver), which takes from about 15 minutes to over an hour. Later runs reuse it.

Then [`ps5/tools/build.sh`](ps5/tools/build.sh) runs inside the image. It:
1. applies `ps5/patches/` to `vendor/ChronicleTwo` (an older copy of the patches still applied there is
   kept in `build/vendor-backup/` and replaced);
2. fetches and builds SDL3, volk, libiconv and FFmpeg for the console;
3. configures upstream's CMake with the PS5 toolchain;
4. compiles, and links the app into **`dist/PPSA99765/`**.

After a `git pull`, run the same command again.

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

Install the packages that [`ps5/docker/Dockerfile`](ps5/docker/Dockerfile) installs, build what its
PS5_Vulkan steps build, then run `ps5/tools/build.sh`.

</details>

## Game data

The console has no setup window, so you extract the disc on your computer with upstream's own
extractor, `dc2data`. Put the image under `rom/`, which git ignores, and run:

```sh
ps5/tools/docker.sh ps5/tools/extract-data.sh "rom/Dark Chronicle (PAL).iso"
```

This builds the extractor (and the FFmpeg it uses for the movies) once, then writes **`run/data.zip`**
(about 3.8 GB) and **`run/data.json`**. `ps5/tools/docker.sh python3 ps5/tools/zip-info.py` prints the
archive's size and entry count.

## Installing and running

### Copying the app to the console

Over FTP, into **`/data/homebrew/PPSA99765/`**:

| From | What |
| --- | --- |
| `dist/PPSA99765/` | everything in it: `eboot.bin`, `symbols.txt`, `sce_sys/`, `sce_module/`, `glyphs/`, `scripts/`, `licenses/` |
| `run/` | `data.zip` and `data.json`, beside `eboot.bin` (not in a `data/` folder) |

- Use the FTP client's **binary** transfer mode.
- Let `data.zip` finish uploading before launching: a launch during the upload finds it incomplete and
  loads nothing (black screen with only the frame counter).
- After a rebuild, only `eboot.bin` and `symbols.txt` change.

The folder on the console:

```text
/data/homebrew/PPSA99765/
  eboot.bin, sce_sys/, sce_module/    the app
  symbols.txt                         function names, for crash reports
  glyphs/, scripts/, licenses/        button art, Luau scripts, licences
  data.zip, data.json                 your extracted game data
  env.txt                             optional: settings as NAME=value lines, e.g. DC2_LOG=debug
  userdata/                           created on first start: saves/, logs/, crash.log, settings
```

ShadowMountPlus shows the folder as a **Chronicle Two** tile on the home screen.

The scripts `ps5/tools/console-files.py data`, `ps5/tools/deploy.sh` and `ps5/tools/run.sh` do the same
copying and launching from the command line (with `PS5_HOST` set to the console's address); the manual
route above is the one tested on hardware.

## Logs and crash reports

| Where | What |
| --- | --- |
| The console log (klog) | everything: the game's log and crash reports |
| `userdata/crash.log` | crash reports, written straight to disk |
| `userdata/logs/` | the game's own log |

To record klog, run klogsrv on the console, then on your computer, before launching:

```sh
nc <console-ip> 3232 > klog.txt
```

On Windows without `nc`, PowerShell can do the same:

```powershell
$c = New-Object Net.Sockets.TcpClient('<console-ip>', 3232)
$r = New-Object IO.StreamReader($c.GetStream())
while (($l = $r.ReadLine()) -ne $null) { $l; Add-Content klog.txt $l }
```

A crash, an uncaught C++ exception or a Rust panic is reported in both klog and `crash.log`, with each
stack frame named from `symbols.txt` (so upload the one from the same build as `eboot.bin`):

```text
[Chronicle Two] fatal signal 6 at 00000008000b90c0 (address 8000b90c2)
[Chronicle Two]   #1  0000000001ee69ba tmalloc_small
[Chronicle Two]   #2  0000000001ee5b55 mspace_malloc
...
```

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
| Black screen with only the frame counter | No game data: klog says `indexed 0 files`. `data.zip` is missing, still uploading, or was uploaded in text mode. Its size on the console must match `run/data.zip`'s. |
| The app crashes | The crash report in klog or `userdata/crash.log` names the frames. Record klog until the app has closed. |
| The console stalls or freezes | Wait before switching it off: a forced power-off can cost a database rebuild (Safe Mode → Rebuild Database). Then launch again with klog recording, to see the last thing the game did. |
| `patch does not apply` while building | `setup-source.sh` replaces older applied patches itself. If it still fails, `git -C vendor/ChronicleTwo/tools/kazarov checkout -- .`, `git -C vendor/ChronicleTwo checkout -- .` and `git submodule update --init --recursive`. |
| `self-signed certificate` while the image builds | A VPN or proxy inspects HTTPS: turn it off for the build. |
| Configure fails | `build/game/configure.log`. Inside Docker it is at `/ps5/build/game/configure.log`, in the `ps5-chronicletwo-build` volume. |
| `imports that no module a title loads exports: …` | Each name needs a stub in `ps5/src/shims.c` and an entry in the `shims=(…)` list in `ps5/tools/link-title.sh`. |
| `<header> not found`, or Linux-only code | Add an `#elif defined(__PROSPERO__)` branch in `vendor/`, then run `setup-source.sh --save`. |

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
  src/                    start-up, platform layer, crash reports, emulated TLS, libc shims, volk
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
- **[LLVM compiler-rt](https://github.com/llvm/llvm-project)**: emulated TLS (`ps5/src/emutls.c`).
- **[SDL](https://github.com/libsdl-org/SDL)**, **[volk](https://github.com/zeux/volk)**,
  **[FFmpeg](https://ffmpeg.org)** (LGPL build) and **[GNU libiconv](https://www.gnu.org/software/libiconv/)**.

Each source file names its licence (MIT, Zlib, GPL-3.0-or-later, MIT OR Apache-2.0, or Apache-2.0 WITH
LLVM-exception), and the texts are in [`LICENSES/`](LICENSES). Not affiliated with Sony, Level-5 or the
ChronicleTwo project.
