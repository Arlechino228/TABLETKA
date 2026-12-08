#!/usr/bin/env bash
# Package the existing CMake Desktop component as a standalone user installer.
set -euo pipefail
[[ $# == 2 ]] || { printf '%s\n' 'Usage: package-linux-desktop.sh BUILD_DIR OUTPUT_DIR' >&2; exit 1; }
source_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
build=$(realpath -- "$1")
output=$(realpath -m -- "$2")
version=$("$build/dynamic-island" --version)
distribution=$(sed -n 's/^#define TABLETKA_UPDATE_DISTRO "\([a-z0-9_-]*\)"$/\1/p' "$build/updateproduct.h")
case $distribution in manjaro|arch) ;; *) printf 'Unsupported installer build distribution: %s\n' "$distribution" >&2; exit 1 ;; esac
[[ $(uname -m) == x86_64 && $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-(beta|dev)\.[0-9]+)?$ ]]
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
DESTDIR="$stage/root" cmake --install "$build" --prefix /tabletka --component Desktop
bundle="$stage/TABLETKA-Desktop"
mkdir -p -- "$bundle" "$output"
cp -- "$stage/root/tabletka/bin/"{dynamic-island,tabletka-update-helper} "$bundle/"
cp -- "$stage/root/tabletka/share/icons/hicolor/scalable/apps/tabletka.svg" "$bundle/"
cp -- "$source_root/data/dynamic-island.desktop.in" "$source_root/LICENSE" "$bundle/"
install -m 755 -- "$source_root/packaging/linux/install.sh" "$bundle/install.sh"
printf '%s\n' "$distribution" > "$bundle/distribution"
tar -C "$stage" -czf "$output/TABLETKA-Linux-x86_64-Desktop-$version.tar.gz" TABLETKA-Desktop
