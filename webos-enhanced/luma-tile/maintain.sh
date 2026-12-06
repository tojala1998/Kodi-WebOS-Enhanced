#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu

state=/var/lib/kodi-luma-tile
app=/media/developer/apps/usr/palm/applications/com.ecklf.luma
home=/var/lib/luma-home
bundle="$state/bundle"
exe="$app/luma"
manifest="$app/appinfo.json"
background="$app/assets/surfaces/kodi-enhanced.png"
logo="$app/assets/logos/kodi-enhanced.png"

digest() {
    sha256sum "$1" | awk '{ print $1 }'
}

version() {
    sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$manifest" | head -n 1
}

replace() {
    # Stage on the destination filesystem so the final rename is atomic.
    pending=$(mktemp "${2%/*}/.kodi-luma-tile.XXXXXX") || return 1
    if ! cp "$1" "$pending" || ! chmod "$3" "$pending" ||
        { [ -e "$2" ] && ! chown "$(stat -c '%u:%g' "$2")" "$pending"; } ||
        ! mv -f "$pending" "$2"; then
        rm -f "$pending"
        return 1
    fi
}

refresh_home() {
    if [ -x "$home/home.sh" ] &&
        grep -q '"enabled"[[:space:]]*:[[:space:]]*true' "$home/state.json" 2>/dev/null &&
        grep -qF "\"$app\"" "$home/state.json"; then
        if grep -q '"method"[[:space:]]*:[[:space:]]*"executable"' "$home/state.json"; then
            home_id=$(sed -n 's/.*"homeId"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$home/state.json")
            case "$home_id" in
                com.webos.app.home|com.webos.app.fullhome)
                    target="/usr/bin/$home_id"
                    mounted=$(awk -v p="$target" '$5 == p { root = $4 } END { print root }' /proc/self/mountinfo)
                    # Renaming over a bind-mounted executable can leave the mount
                    # rooted at the installer's deleted staging path.
                    case "$mounted" in
                        */com.ecklf.luma/luma//deleted) ;;
                        */apps/usr/palm/applications/com.ecklf.luma/*//deleted)
                            checksum=$(digest "$target")
                            if awk -v h="$checksum" '$2 == h || $3 == h { found=1 } END { exit !found }' "$bundle/builds.tsv"; then
                                umount -l "$target" || return 1
                            fi
                            ;;
                    esac
                    ;;
            esac
        fi
        sh "$home/home.sh" apply
    fi
}

change_tile() {
    exec 8>"$state/apply.lock"
    flock -w 8 8 || return 1
    if [ "$1" = disable ]; then
        rm -f "$state/enabled"
    else
        [ -f "$state/enabled" ] || return 0
    fi
    [ -r "$manifest" ] && [ -f "$exe" ] && [ ! -L "$exe" ] || return 0
    installed=$(version)
    case "$installed" in ''|*[!0-9.]*) return 0 ;; esac
    if [ "$1" = apply ] && [ "$(cat "$state/blocked-version" 2>/dev/null || true)" = "$installed" ]; then
        return 0
    fi
    row=$(awk -v v="$installed" 'NF == 3 && $1 == v { print $2, $3; exit }' "$bundle/builds.tsv")
    if [ -z "$row" ]; then
        printf 'No Kodi tile build for Luma %s.\n' "$installed"
        return 0
    fi
    read -r stock patched <<EOF
$row
EOF
    binary="$bundle/builds/$installed/luma"
    original="$bundle/builds/$installed/stock"
    current=$(digest "$exe")
    if [ "$current" != "$stock" ] && [ "$current" != "$patched" ]; then
        printf 'Luma %s executable does not match this pack.\n' "$installed"
        return 0
    fi
    if [ "$(digest "$binary")" != "$patched" ]; then
        printf 'Kodi tile build for Luma %s failed its checksum.\n' "$installed" >&2
        return 1
    fi
    if [ "$(digest "$original")" != "$stock" ]; then
        printf 'Stock Luma %s backup failed its checksum.\n' "$installed" >&2
        return 1
    fi
    if [ "$1" = disable ]; then
        if [ "$current" = "$patched" ]; then
            replace "$original" "$exe" 0755 || return 1
            refresh_home || return 1
        fi
        printf 'Disabled Kodi tile maintenance.\n'
        return 0
    fi
    if [ "$current" = "$patched" ] &&
        cmp -s "$bundle/art/background.png" "$background" &&
        cmp -s "$bundle/art/logo.png" "$logo"; then
        return 0
    fi
    # The developer installer can replace files before its Home refresh is complete.
    [ "$(version)" = "$installed" ] && [ "$(digest "$exe")" = "$current" ] || return 1
    replace "$bundle/art/background.png" "$background" 0644 || return 1
    replace "$bundle/art/logo.png" "$logo" 0644 || return 1
    if [ "$current" = "$stock" ]; then
        [ "$(version)" = "$installed" ] && [ "$(digest "$exe")" = "$stock" ] || return 1
        if ! LD_LIBRARY_PATH="$app/lib" LD_TRACE_LOADED_OBJECTS=1 "$binary" >"$state/runtime.log" 2>&1 ||
            grep -q 'not found' "$state/runtime.log"; then
            printf 'Luma %s tile executable could not load its dependencies.\n' "$installed" >&2
            printf '%s\n' "$installed" >"$state/blocked-version"
            return 1
        fi
        replace "$binary" "$exe" 0755 || return 1
    fi
    if ! refresh_home; then
        if [ "$current" = "$stock" ] && [ "$(digest "$exe")" = "$patched" ]; then
            replace "$original" "$exe" 0755
            refresh_home || true
        fi
        printf '%s\n' "$installed" >"$state/blocked-version"
        printf 'Luma Home could not reload the Kodi tile.\n' >&2
        return 1
    fi
    printf 'Applied Kodi tile to Luma %s.\n' "$installed"
}

watch_tile() {
    exec 9>"$state/watch.lock"
    flock -n 9 || exit 0
    armed=
    checked=
    while [ -f "$state/enabled" ]; do
        if key=$(stat -c '%d:%i:%s:%Y' "$manifest" "$exe" "$bundle/builds.tsv" 2>/dev/null); then
            key="$key
$(stat -c '%d:%i:%s:%Y' "$background" "$logo" 2>/dev/null || true)"
            if [ "$key" = "$armed" ] && [ "$key" != "$checked" ]; then
                if sh "$state/maintain.sh" apply; then
                    checked=$key
                fi
            fi
            armed=$key
        else
            armed=
            checked=
        fi
        sleep 15
    done
}

case "${1:-start}" in
    start)
        [ -f "$state/enabled" ] || exit 0
        nohup sh "$state/maintain.sh" watch </dev/null >>"$state/tile.log" 2>&1 &
        ;;
    apply|disable) change_tile "$1" ;;
    watch) watch_tile ;;
    *) printf 'Usage: %s [start|apply|disable]\n' "$0" >&2; exit 2 ;;
esac
