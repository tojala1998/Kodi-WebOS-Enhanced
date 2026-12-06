#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu

source=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
state=/var/lib/kodi-luma-tile
hooks=/var/lib/webosbrew/init.d
hook="$hooks/66-kodi-luma-tile"

[ "$(id -u)" = 0 ] && [ -d "$hooks" ] && [ -x /var/lib/webosbrew/startup.sh ] || {
    printf '%s\n' 'Run as root with Homebrew Channel startup enabled.' >&2
    exit 1
}
[ ! -L "$state" ] || exit 1
umask 077
[ -d "$state" ] || mkdir "$state"
[ "$(stat -c '%u:%a' "$state")" = 0:700 ] || exit 1
exec 8>"$state/apply.lock"
flock -w 15 8
stage=$(mktemp -d "$state/.install.XXXXXX")
pending=$(mktemp "$hooks/.kodi-luma-tile.XXXXXX")
trap 'rm -f "$pending"; rm -rf "$stage"' EXIT
sh -n "$source/maintain.sh"
mkdir "$stage/bundle"
cp -R "$source/art" "$source/builds" "$source/builds.tsv" "$stage/bundle/"
cp "$source/maintain.sh" "$stage/maintain.sh"
printf '#!/bin/sh\nexec sh /var/lib/kodi-luma-tile/maintain.sh start\n' >"$pending"
chmod 755 "$pending"
if [ -d "$state/bundle" ]; then
    mv "$state/bundle" "$stage/previous"
fi
if ! mv "$stage/bundle" "$state/bundle"; then
    if [ -d "$stage/previous" ]; then mv "$stage/previous" "$state/bundle"; fi
    exit 1
fi
mv -f "$stage/maintain.sh" "$state/maintain.sh"
mv -f "$pending" "$hook"
rm -f "$state/blocked-version"
: > "$state/enabled"
flock -u 8
exec 8>&-
sh "$state/maintain.sh" apply
"$hook"
printf '%s\n' 'Kodi tile maintenance is enabled.'
