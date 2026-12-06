#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Bundle prebuilt Luma executables with their official version fingerprints."""

import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import tarfile
import time


HERE = Path(__file__).resolve().parent
APP = "usr/palm/applications/com.ecklf.luma"
ROOT = "kodi-luma-tile"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def add_bytes(bundle, name, data, mode=0o644):
    entry = tarfile.TarInfo(f"{ROOT}/{name}")
    entry.size = len(data)
    entry.mode = mode
    entry.mtime = int(time.time())
    bundle.addfile(entry, io.BytesIO(data))


def add_build(bundle, version, original, patched):
    members = subprocess.check_output(["ar", "t", original], text=True).splitlines()
    data, = [name for name in members if name.startswith("data.tar")]
    archive = subprocess.check_output(["ar", "p", original, data])
    with tarfile.open(fileobj=io.BytesIO(archive)) as stock:
        manifest = json.load(stock.extractfile(f"{APP}/appinfo.json"))
        if manifest["version"] != version or manifest["id"] != "com.ecklf.luma":
            raise ValueError(f"{original} does not contain Luma {version}")
        official = stock.extractfile(f"{APP}/luma").read()
        for entry in stock:
            if entry.isfile() and (entry.name == f"{APP}/LICENSE" or
                                   entry.name.startswith(f"{APP}/licenses/")):
                relative = entry.name[len(APP) + 1:]
                add_bytes(bundle, f"builds/{version}/{relative}", stock.extractfile(entry).read())

    modified = Path(patched).read_bytes()
    for executable in (official, modified):
        if executable[:6] != b"\x7fELF\x01\x01" or executable[18:20] != b"\x28\x00":
            raise ValueError(f"Luma {version} requires a 32-bit ARM executable")
    if official == modified:
        raise ValueError(f"The patched Luma {version} executable matches stock")
    add_bytes(bundle, f"builds/{version}/stock", official, 0o755)
    add_bytes(bundle, f"builds/{version}/luma", modified, 0o755)
    return f"{version}\t{digest(official)}\t{digest(modified)}\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--build", nargs=3, action="append", required=True,
                        metavar=("VERSION", "OFFICIAL_IPK", "PATCHED_BINARY"))
    args = parser.parse_args()
    versions = [build[0] for build in args.build]
    if len(versions) != len(set(versions)) or any(not re.fullmatch(r"\d+\.\d+\.\d+", v)
                                                 for v in versions):
        parser.error("Expected unique numeric Luma versions")

    with tarfile.open(args.output, "w:gz") as bundle:
        for filename in ("README.md", "install.sh", "maintain.sh", "card.patch", "art/background.png",
                         "art/logo.png"):
            add_bytes(bundle, filename, (HERE / filename).read_bytes())
        license_text = HERE.parents[1] / "LICENSES/GPL-2.0-or-later"
        add_bytes(bundle, "LICENSE", license_text.read_bytes())
        registry = "".join(add_build(bundle, *build) for build in args.build)
        add_bytes(bundle, "builds.tsv", registry.encode())


if __name__ == "__main__":
    main()
