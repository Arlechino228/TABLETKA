#!/usr/bin/env bash
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail 'Run this installer as the desktop user.'
[[ $# -le 1 ]] || fail 'Usage: install.sh [--uninstall]'
case ${1:-} in ''|--uninstall) ;; *) fail 'Usage: install.sh [--uninstall]' ;; esac

prefix="$HOME/.local"
[[ $prefix =~ ^/[A-Za-z0-9_./\ -]+$ ]] || fail 'This installer requires a home path without desktop-entry metacharacters.'
data="$prefix/share"
[[ ${XDG_DATA_HOME:-$data} == "$data" ]] || fail 'This bundle expects XDG_DATA_HOME to use ~/.local/share.'
app="$prefix/bin/dynamic-island"
helper="$prefix/bin/tabletka-update-helper"
desktop="$data/applications/dynamic-island.desktop"
icon="$data/icons/hicolor/scalable/apps/tabletka.svg"
uninstaller="$prefix/bin/tabletka-desktop-uninstall"
marker="$data/tabletka/desktop-installation"
state="$prefix/bin/.tabletka-update"
paths=("$app" "$helper" "$desktop" "$icon" "$uninstaller")

if [[ ${1:-} == --uninstall ]]; then
    [[ -f $marker && ! -L $marker && $(<"$marker") == TABLETKA-Desktop-v1 ]] || fail 'No installation owned by this bundle was found.'
    [[ ! -e $state/pending.json && ! -e $state/transaction.lock ]] || fail 'Finish the pending TABLETKA update before uninstalling.'
    if [[ -x $app ]]; then
        "$app" --quit || fail 'Could not close the running TABLETKA instance.'
    fi
    autostart="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/dynamic-island.desktop"
    if [[ -f $autostart && ! -L $autostart ]] && grep -Fxq -- "Exec=$app" "$autostart"; then
        rm -- "$autostart"
    fi
    if [[ -d $state && ! -L $state ]]; then
        rm -f -- "$state/previous" "$state/backup" "$state/candidate" "$state/healthy" "$state/history.json"
        rmdir -- "$state" 2>/dev/null || true
    fi
    rm -f -- "${paths[@]}" "$marker"
    printf '%s\n' 'TABLETKA Desktop removed. User preferences and app data were kept.'
    exit 0
fi

bundle=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || fail 'This bundle requires Linux x86_64.'
distribution=$(sed -n 's/^ID=//p' /etc/os-release)
[[ ${distribution//\"/} == "$(<"$bundle/distribution")" ]] || fail 'This bundle was built for a different distribution.'
for binary in "$bundle/dynamic-island" "$bundle/tabletka-update-helper"; do
    dependencies=$(LC_ALL=C ldd "$binary") || fail "Could not read runtime dependencies for $binary."
    if grep -F 'not found' <<< "$dependencies" >&2; then
        fail 'Install the runtime dependencies listed in the TABLETKA guide.'
    fi
done
"$bundle/dynamic-island" --version
for path in "${paths[@]}" "$marker"; do
    [[ ! -e $path && ! -L $path ]] || fail "Existing installation file: $path. Keep using its original installation or updater."
done
mkdir -p -- "$prefix"
[[ $(realpath -- "$prefix") == "$prefix" ]] || fail 'The updater requires a real ~/.local directory.'
for path in "${paths[@]}" "$marker"; do
    parent=$(dirname -- "$path")
    mkdir -p -- "$parent"
    [[ $(realpath -- "$parent") == "$parent" ]] || fail "Installer destination is redirected: $parent"
done

stage=$(mktemp -d "$prefix/.tabletka-install.XXXXXX")
created=()
cleanup() {
    local status=$?
    if (( status != 0 && ${#created[@]} )); then
        rm -f -- "${created[@]}"
    fi
    rm -rf -- "$stage"
    return "$status"
}
trap cleanup EXIT
cp -- "$bundle/dynamic-island" "$bundle/tabletka-update-helper" "$bundle/tabletka.svg" "$stage/"
cp -- "$bundle/install.sh" "$stage/tabletka-desktop-uninstall"
chmod 755 -- "$stage/dynamic-island" "$stage/tabletka-update-helper" "$stage/tabletka-desktop-uninstall"
sed "s|@CMAKE_INSTALL_FULL_BINDIR@|$prefix/bin|g" "$bundle/dynamic-island.desktop.in" > "$stage/dynamic-island.desktop"
printf '%s\n' TABLETKA-Desktop-v1 > "$stage/desktop-installation"

for path in "${paths[@]}" "$marker"; do
    ln -T -- "$stage/${path##*/}" "$path"
    created+=("$path")
done
printf 'Installed TABLETKA Desktop. Open it from the application menu or run "%s".\n' "$app"
