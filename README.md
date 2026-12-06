# Kodi WebOS Enhanced

Kodi WebOS Enhanced is an independent fork of Kodi for LG webOS TVs. It adds USB drive detection and automatic video library scans. Kodi USB Companion gives the app read-only access to drives that webOS has already mounted.

## Upstream Kodi

This fork is based on **Kodi 22.0-RC2**, internal version **21.90.902**, at [upstream revision d686683a55d50e576dd282f53fb2bf9914931b38](https://github.com/xbmc/xbmc/commit/d686683a55d50e576dd282f53fb2bf9914931b38). The stock package tested on the TV reported `Git:20261109-d686683a55d`. Credit for Kodi and the original webOS port goes to [Team Kodi and the Kodi Foundation](https://kodi.tv/about/) and the [upstream contributors](https://github.com/xbmc/xbmc/graphs/contributors).

The Kodi source and the USB companion are licensed under [GPL-2.0-or-later](LICENSE.md). Original notices are retained throughout the tree.

## Enhancements

- **USB detection.** Kodi lists USB mounts exposed in its app jail as removable drives under Files. The companion runs at TV boot and gives the enhanced app read-only access to USB filesystems already mounted by webOS. It keeps mount paths stable across reconnects using the volume UUID when available.
- **Automatic library scans.** With **Update library on startup** enabled, Kodi queues a scan for configured video sources on a newly mounted drive. The scan uses Kodi’s progress preference. Once the scan finishes, Kodi refreshes Home if it is already open and playback is idle.
- **Clean exit.** Kodi quits when you go to webOS Home or switch to another app, so opening Kodi again starts a fresh session.
- **Gradient theme.** The launcher icon, Estuary Home logo, and Estuary's default color scheme use a teal, periwinkle, and pink palette.

## Hardware and playback tests

The test TV is an **LG OLED55C1PUB** running **webOS TV 6.5.3**, SDK **6.5.3**, firmware **03.53.45**, system build **20250913080742**.

| Test | Result |
| --- | --- |
| NTFS USB drive with Kodi USB Companion prototype | webOS mounted the drive. The Homebrew prototype exposed it read-only to Kodi automatically. |
| Library scan after USB attachment | The prototype queued a scan after mount and indexed six movies and eight TV episodes across both configured sources. The Home screen refresh was verified separately. |
| Sustained high-bitrate USB playback | A 67.5-second 4K *Dune (2021)* clip averaged 99.2 Mb/s. Playback was smooth on the test TV. |
| Homebrew installation | Homebrew Channel downloaded the release IPK from GitHub, verified its SHA-256, and installed it. The enhanced app launched and opened the restored library. |
| Installed build with USB attached | Kodi detected Media and automatically scanned Movies and TV Shows. |
| USB drive attached during TV reboot | The companion started at boot. Kodi automatically scanned both sources after the drive mounted. |
| Leaving Kodi and reopening it | Switching to webOS Home or Homebrew Channel made Kodi exit cleanly. The launcher started a new Kodi process. |
| Estuary Gradient skin | The standalone skin loaded under its own add-on ID on Kodi 22 RC2. The bundled skin and its gradient logo were checked on the same C1. |

## Build and install

Build the ARM32 webOS package using the [upstream build instructions](docs/README.webOS.md). Set `-DAPP_PACKAGE=org.xbmc.kodi.enhanced` when generating the CMake project so the IPK uses this project's application ID.

### Install and update through Homebrew Channel

Once the first release is published, open **Homebrew Channel → Settings → Add repository** and enter:

```text
https://github.com/tojala1998/Kodi-WebOS-Enhanced/releases/latest/download/apps.json
```

Select **Kodi WebOS Enhanced** from the catalog. Each new release uses the same app ID and an increased version, so Homebrew Channel can offer the update in place. [Homebrew Channel repository documentation](https://github.com/webosbrew/docs/blob/main/test/repo.json)

For USB access, extract the Kodi USB Companion archive from the [release](https://github.com/tojala1998/Kodi-WebOS-Enhanced/releases/latest) and copy its folder to your rooted TV. Run the installer as root from that folder:

```sh
sh install.sh
```

Open **Videos → Files** in the enhanced app and choose the mounted USB drive. Add your Movies or TV Shows folder as a video source and set its content type. Enable **Settings → Media → Library → Update library on startup** to scan those sources when the drive mounts.

If you are migrating from an earlier USB helper, you can preserve an existing source path by mapping the drive's filesystem UUID to its existing folder name. Each line of `/var/lib/webosbrew/kodi-usb-companion.aliases` contains a UUID and a folder name separated by whitespace. The companion reads this file when it is owned by root with permissions `0600`.

### Install Estuary Gradient on Kodi 22

Download the `skin.estuary.gradient-*.zip` asset from the [latest release](https://github.com/tojala1998/Kodi-WebOS-Enhanced/releases/latest) and open it through **Add-ons → Install from zip file** in Kodi. Then select **Estuary Gradient** under **Settings → Interface → Skin**. The ZIP installs alongside Estuary and carries the skin changes from this project. It requires Kodi's GUI add-on API 5.18.0.

### Install the Kodi tile for Luma

The optional Luma tile uses the gradient across the full 16:9 card with a white Kodi logo. The tile pack reapplies the artwork after supported Luma updates. [Installation and supported versions](webos-enhanced/luma-tile/README.md)

### Publish a revision

Set `-DWEBOS_ENHANCED_PACKAGE_VERSION=<version>` at build time. Choose a version greater than the latest published version. Prepare the assets from the tested IPK:

```sh
python3 webos-enhanced/prepare-release.py path/to/the-built.ipk release
```

Attach the resulting IPK, manifest, `apps.json`, icon, companion archive, and Estuary Gradient ZIP to the matching GitHub release tag `v<version>`. Publish them together and mark that release as latest. The Homebrew catalog always reads the latest release and verifies the IPK against the SHA-256 in its manifest.
