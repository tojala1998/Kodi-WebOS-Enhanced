# Kodi tile for Luma

This add-on gives **Kodi WebOS Enhanced** a full-width teal, periwinkle, and pink card with a separate white logo in Luma. It follows the visual treatment Luma uses for its curated app cards and matches Kodi by its app ID, `org.xbmc.kodi.enhanced`.

## Install

Use a rooted webOS TV with Homebrew Channel startup enabled and the official **Luma 3.5.1 or 3.14.0** package installed. The add-on is intended for Luma's existing Home integration.

Download `kodi-luma-tile-1.tar.gz` from the [Kodi tile release](https://github.com/tojala1998/Kodi-WebOS-Enhanced/releases/tag/kodi-luma-tile-v1). Verify its SHA-256 against the release, then copy it to the TV and run these commands as root.

```sh
cd /tmp
tar -xzf kodi-luma-tile-1.tar.gz
sh kodi-luma-tile/install.sh
```

The installer restores the two artwork files and applies the matching launcher build after a supported Luma update. It starts with the TV and watches for changes to Luma's package files. A supported update can take up to two checks, roughly 30 seconds, after the package files settle. Luma Home reloads using its existing Home integration.

An unsupported Luma version runs normally using its own tile renderer. Install a newer tile pack when a build for that version is available. The watcher uses local files and verifies the installed executable against the official Luma build before it applies anything.

To restore the official executable for the current supported version, run the following command.

```sh
sh /var/lib/kodi-luma-tile/maintain.sh disable
```

The watcher log is `/var/lib/kodi-luma-tile/tile.log`.

## Build for another Luma version

Check out the official Luma tag and apply `card.patch`. Use the [Luma ARM build instructions](https://github.com/ecklf/lg-luma/blob/main/development.md#toolchain-and-commands) to build the launcher. Obtain the official IPK for the same tag and verify it against the Luma release checksum. Run this command from `webos-enhanced/luma-tile` in the Kodi WebOS Enhanced source tree, substituting the version and paths. Repeat `--build` to include several versions in one archive.

```sh
python3 prepare-bundle.py kodi-luma-tile-1.tar.gz \
  --build 3.14.0 path/to/official.ipk path/to/patched/luma
```

Luma is developed by [ecklf and contributors](https://github.com/ecklf/lg-luma) under the MIT license. The Kodi mark comes from [Team Kodi's media assets](https://github.com/xbmc/xbmc/blob/master/media/vendor_logo.png). The bundle includes the release notices for the Luma executables.
