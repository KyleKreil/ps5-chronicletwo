<div align="center">

<img src="ps5/sce_sys/icon0.png" alt="Chronicle Two" width="160">

# Chronicle Two for PS5

**PS5 homebrew port of [ChronicleTwo](https://github.com/TheMoonPeople/ChronicleTwo),
the Dark Chronicle / Dark Cloud 2 decompilation and its native port.**

![upstream](https://img.shields.io/badge/upstream-1dc0c47-blue)
![title](https://img.shields.io/badge/title%20ID-PPSA98989-purple)

</div>

## Contents

- [Requirements](#requirements)
- [Building](#building)
- [Installing and running](#installing-and-running)
- [Working on the port](#working-on-the-port)
- [Credits](#credits)

## Requirements

**To build:**
- Linux, **or** Docker on Windows or macOS.
- About 30 GB of free disk space.

**To run:**
- A jailbroken PS5 with:
  - [etaHEN](https://github.com/etaHEN/etaHEN), or an equivalent, to enable homebrew;
  - [ShadowMountPlus](https://github.com/drakmor/ShadowMountPlus), which shows folders in `/data/homebrew` as apps;
  - an FTP server such as [ftpsrv](https://github.com/ps5-payload-dev/ftpsrv) (port 2121);
- Your own **PAL** disc image of *Dark Chronicle* (the European release). Upstream supports PAL only.

## Building

```sh
git clone https://github.com/KyleKreil/ps5-chronicletwo
cd ps5-chronicletwo
```

**Linux:**

```sh
./build.sh "/path/to/Dark Chronicle (PAL).iso"
```

**Windows, macOS (Docker):** put the disc image in `rom/` inside the repository, then:

```sh
ps5/tools/docker.sh
ps5/tools/docker.sh ps5/tools/extract-data.sh "rom/Dark Chronicle (PAL).iso"
```

The app is built into **`dist/PPSA98989/`** and the game data into **`run/`**.

## Installing and running

### Copying the app to the console

Over FTP, into **`/data/homebrew/PPSA98989/`**:

| From | What |
| --- | --- |
| `dist/PPSA98989/` | everything in it: `eboot.bin`, `symbols.txt`, `sce_sys/`, `sce_module/`, `glyphs/`, `scripts/`, `licenses/` |
| `run/` | `data.zip` and `data.json`, beside `eboot.bin` (not in a `data/` folder) |

The folder on the console:

```text
/data/homebrew/PPSA98989/
  eboot.bin, sce_sys/, sce_module/    the app
  symbols.txt                         function names, for crash reports
  glyphs/, scripts/, licenses/        button art, Luau scripts, licences
  data.zip, data.json                 your extracted game data
  env.txt                             optional: settings as NAME=value lines, e.g. DC2_LOG=debug
  userdata/                           created on first start: saves/, logs/, crash.log, settings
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
./build.sh                         # rebuild (Docker: ps5/tools/docker.sh)
```

Host tests for the console layer's pure logic: `bash ps5/tests/run.sh`

## Credits

Builds on [ChronicleTwo](https://github.com/TheMoonPeople/ChronicleTwo), Mihawk's
[PS5_Vulkan](https://github.com/mihawk-99/PS5_Vulkan),
[PS5_Mesa](https://github.com/mihawk-99/PS5_Mesa) and
[PS5_PayloadSDK](https://github.com/mihawk-99/PS5_PayloadSDK), and
[rlx](https://github.com/MIT-RLX/rlx). Each source file names its license; the texts are in [`LICENSES/`](LICENSES).

---

Not affiliated with Sony, Level-5 or the ChronicleTwo project.
