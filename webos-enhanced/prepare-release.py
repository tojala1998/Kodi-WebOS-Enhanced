#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Prepare GitHub Release assets for Homebrew Channel."""

import argparse
import hashlib
import io
import json
import re
import shutil
import subprocess
import tarfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path
from urllib.parse import quote


APP_ID = "org.xbmc.kodi.enhanced"
TITLE = "Kodi WebOS Enhanced"
REPOSITORY = "https://github.com/tojala1998/Kodi-WebOS-Enhanced"
PROJECT = Path(__file__).resolve().parent.parent
SKIN_ID = "skin.estuary.gradient"


def open_ipk_data(ipk):
    members = subprocess.check_output(["ar", "t", ipk], text=True).splitlines()
    data, = [name for name in members if name.startswith("data.tar")]
    archive = subprocess.check_output(["ar", "p", ipk, data])
    return tarfile.open(fileobj=io.BytesIO(archive))


def appinfo_from_ipk(ipk):
    with open_ipk_data(ipk) as tar:
        appinfo, = [
            entry
            for entry in tar.getmembers()
            if entry.isfile() and entry.name.endswith("/" + APP_ID + "/appinfo.json")
        ]
        return json.load(tar.extractfile(appinfo))


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def write_skin_zip(ipk, output, version):
    prefix = "/addons/skin.estuary/"
    with open_ipk_data(ipk) as tar:
        files = {
            entry.name.split(prefix, 1)[1]: entry
            for entry in tar.getmembers()
            if entry.isfile() and prefix in entry.name
        }
        required = {
            "LICENSE.txt",
            "addon.xml",
            "colors/defaults.xml",
            "extras/backgrounds/gradient-background.jpg",
            "extras/kodi-gradient-logo.png",
            "media/Textures.xbt",
        }
        if missing := required - files.keys():
            raise ValueError(f"Packaged Estuary is missing: {', '.join(sorted(missing))}")

        addon = ET.parse(tar.extractfile(files.pop("addon.xml"))).getroot()
        addon.attrib.update(id=SKIN_ID, name="Estuary Gradient", version=version)
        metadata = addon.find("./extension[@point='xbmc.addon.metadata']")
        metadata.find("source").text = REPOSITORY
        for node in list(metadata):
            if node.tag in {"summary", "description", "disclaimer", "forum"}:
                metadata.remove(node)
        ET.SubElement(metadata, "summary").text = "A teal, periwinkle, and pink Estuary skin"
        ET.SubElement(metadata, "description").text = (
            "A gradient variation of Estuary by the Kodi WebOS Enhanced project. "
            "Based on Estuary by phil65 and the Kodi contributors."
        )
        assets = metadata.find("assets")
        for node in list(assets):
            if node.tag != "icon":
                assets.remove(node)
        ET.indent(addon)

        filename = f"{SKIN_ID}-{version}.zip"
        with zipfile.ZipFile(output / filename, "w", zipfile.ZIP_DEFLATED) as skin:
            skin.writestr(f"{SKIN_ID}/addon.xml", ET.tostring(addon, encoding="utf-8"))
            files.pop("resources/icon.png", None)
            skin.write(output / "kodi-enhanced-icon.png", f"{SKIN_ID}/resources/icon.png")
            skin.write(PROJECT / "LICENSES/GPL-2.0-or-later", f"{SKIN_ID}/COPYING")
            for name, entry in files.items():
                with tar.extractfile(entry) as source, skin.open(f"{SKIN_ID}/{name}", "w") as dest:
                    shutil.copyfileobj(source, dest)
    return filename


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipk", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    info = appinfo_from_ipk(args.ipk)
    version = info["version"]
    if (
        info["id"] != APP_ID
        or info["type"] != "native"
        or info["title"] != TITLE
        or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version)
    ):
        parser.error("Expected a versioned Kodi WebOS Enhanced native IPK")

    tag = f"v{version}"
    assets = f"{REPOSITORY}/releases/download/{tag}"
    manifest_name = f"{APP_ID}.manifest.json"
    icon_name = "kodi-enhanced-icon.png"
    icon_url = f"{assets}/{icon_name}"
    args.output.mkdir(parents=True, exist_ok=True)
    package = args.output / args.ipk.name
    if args.ipk.resolve() != package.resolve():
        shutil.copyfile(args.ipk, package)
    with package.open("rb") as data:
        digest = hashlib.file_digest(data, "sha256").hexdigest()

    shutil.copyfile(PROJECT / "tools/webOS/packaging/largeIcon.png", args.output / icon_name)
    write_json(
        args.output / manifest_name,
        {
            "id": APP_ID,
            "version": version,
            "type": "native",
            "title": TITLE,
            "appDescription": "Kodi with USB drive detection and automatic library scans for LG webOS.",
            "iconUri": icon_url,
            "sourceUrl": REPOSITORY,
            "rootRequired": True,
            "ipkUrl": f"{assets}/{quote(package.name, safe='')}",
            "ipkHash": {"sha256": digest},
        },
    )
    write_json(
        args.output / "apps.json",
        {
            "paging": {"page": 1, "count": 1, "maxPage": 1, "itemsTotal": 1},
            "packages": [
                {
                    "id": APP_ID,
                    "title": TITLE,
                    "iconUri": icon_url,
                    "manifestUrl": f"{assets}/{manifest_name}",
                }
            ],
        },
    )

    companion = PROJECT / "webos-enhanced/usb-companion"
    companion_name = f"kodi-usb-companion-{version}"
    with tarfile.open(args.output / f"{companion_name}.tar.gz", "w:gz") as archive:
        archive.add(companion, arcname=companion_name)
        archive.add(PROJECT / "LICENSES/GPL-2.0-or-later", arcname=f"{companion_name}/LICENSE")
    skin_name = write_skin_zip(package, args.output, version)
    print(f"Prepared {tag}: {package.name}, {manifest_name}, apps.json, {icon_name}, "
          f"{companion_name}.tar.gz, and {skin_name}")


if __name__ == "__main__":
    main()
