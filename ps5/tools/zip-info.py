#!/usr/bin/env python3
"""Where entries sit in an extracted data.zip, for reads the console gets wrong.

    ps5/tools/docker.sh python3 ps5/tools/zip-info.py [ENTRY]

ENTRY defaults to dungeon/msg/mostalk5_5.txt; the archive is run/data.zip.

SPDX-License-Identifier: MIT
"""
import os
import sys
import zipfile

path = "run/data.zip"
name = sys.argv[1] if len(sys.argv) > 1 else "dungeon/msg/mostalk5_5.txt"
entries = zipfile.ZipFile(path).infolist()
by_offset = sorted(entries, key=lambda e: e.header_offset)
print(f"{path}: {os.path.getsize(path):,} bytes, {len(entries):,} entries")
print(f"entries starting past 2 GiB: {sum(e.header_offset >= 2**31 for e in entries):,}")
print(f"first entry past 2 GiB: {next((e.filename for e in by_offset if e.header_offset >= 2**31), 'none')}")
for entry in entries:
    if entry.filename == name:
        print(f"{name}: starts at {entry.header_offset:,} ({entry.header_offset / 2**30:.2f} GiB)")
        break
else:
    print(f"{name}: not in the archive")
