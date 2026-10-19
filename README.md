# ChronicleTwo for PS5 (proof of concept)

An unofficial, experimental attempt to run [ChronicleTwo](https://github.com/TheMoonPeople/ChronicleTwo)
(the Dark Chronicle / Dark Cloud 2 decompilation and its native port) as a homebrew title on a
jailbroken PS5. Expect crashes.

- `vendor/ChronicleTwo` — upstream, pinned by submodule. PS5 changes live in `ps5/patches/`, not in a fork.
- `ps5/` — the console layer: SDL3 drivers, platform code, CMake glue, link and deploy tools.

No game data, Sony software or keys are in this repository. You supply your own PAL disc image.
ChronicleTwo has no licence file: do not redistribute builds.
