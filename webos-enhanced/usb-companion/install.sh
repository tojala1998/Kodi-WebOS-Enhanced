#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu

[ "$(id -u)" = 0 ] || { printf '%s\n' 'Run this installer as root on the TV.'; exit 1; }
dir=/var/lib/webosbrew/init.d
[ -d "$dir" ] && [ -x /var/lib/webosbrew/startup.sh ] ||
    { printf '%s\n' 'Homebrew Channel boot hooks are unavailable.'; exit 1; }

source="$(dirname "$0")/65-kodi-usb-companion"
target="$dir/65-kodi-usb-companion"
umask 022
pending=$(mktemp "$dir/.kodi-usb-companion.XXXXXX")
trap 'rm -f "$pending"' EXIT
cp "$source" "$pending"
sh -n "$pending"
chmod 755 "$pending"
mv -f "$pending" "$target"
"$target"
printf '%s\n' 'Kodi USB Companion is installed and registered for TV startup.'
