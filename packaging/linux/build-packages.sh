#!/usr/bin/env bash
# Build launcher's .deb and .rpm from a staged package tree.
#
#   packaging/linux/build-packages.sh STAGED VERSION OUT
#
# STAGED is the folder the tar package is made from (bin/launcher, share/,
# README.md), VERSION the package version (0.1.0, or 0.1.0-dev-abc1234 for a
# build between releases) and OUT the folder the two packages are written to,
# as launcher-VERSION-linux-x86_64.deb and .rpm. Run from the repository root;
# nfpm (https://nfpm.goreleaser.com) must be on PATH.
#
# The program installs to /opt/launcher, keeping bin/ beside share/ as it
# expects, with /usr/bin/launcher a link to it and a menu entry. The
# dependencies are worked out from the binary itself: dpkg-shlibdeps names
# the Debian packages that provide its libraries, and the .rpm requires each
# library by its soname, as rpm's own automatic dependencies would.
set -euo pipefail

staged="$(cd "$1" && pwd)"
version="$2"
mkdir -p "$3"
out="$(cd "$3" && pwd)"
app=launcher
binary="$staged/bin/$app"

maintainer="$(sed -n 's/^maintainers = \["\(.*\)"\]$/\1/p' alire.toml)"
homepage="$(sed -n 's/^website = "\(.*\)"$/\1/p' alire.toml)"
license="$(sed -n 's/^licenses = "\(.*\)"$/\1/p' alire.toml)"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# A copy with the permissions a system install has, whatever the umask the
# staged tree was made under: directories and the program 0755, data 0644.
cp -R "$staged" "$work/stage"
staged="$work/stage"
binary="$staged/bin/$app"
find "$staged" -type d -exec chmod 0755 {} +
find "$staged" -type f -exec chmod 0644 {} +
chmod 0755 "$binary"

# Debian dependencies: dpkg-shlibdeps wants a debian/control to read; a
# minimal one is enough to have it report the packages behind each library.
mkdir -p "$work/shlibs/debian"
printf 'Source: %s\n\nPackage: %s\nArchitecture: any\n' "$app" "$app" > "$work/shlibs/debian/control"
deb_depends="$(cd "$work/shlibs" && dpkg-shlibdeps -O -e"$binary" 2> /dev/null \
               | sed -n 's/^shlibs:Depends=//p')"
if [ -z "$deb_depends" ]; then
  echo "build-packages: dpkg-shlibdeps found no dependencies for $binary" >&2
  exit 1
fi

# RPM dependencies: each NEEDED library by soname, 64-bit.
rpm_depends="$(objdump -p "$binary" | awk '/NEEDED/ { print $2 }' | sort -u)"

{
  echo "name: $app"
  echo "arch: amd64"
  echo "platform: linux"
  echo "version: \"$version\""
  echo "section: utils"
  echo "priority: optional"
  echo "maintainer: \"$maintainer\""
  echo "homepage: \"$homepage\""
  echo "license: \"$license\""
  echo "description: |"
  echo "  A small keyboard-driven application launcher: type to filter the"
  echo "  installed applications, use the arrow keys to choose one and Enter to"
  echo "  start it. It draws with Vulkan."
  echo "contents:"
  echo "  - src: $staged/bin/$app"
  echo "    dst: /opt/$app/bin/$app"
  echo "    file_info: { mode: 0755 }"
  echo "  - src: $staged/share"
  echo "    dst: /opt/$app/share"
  echo "    type: tree"
  echo "  - src: /opt/$app/bin/$app"
  echo "    dst: /usr/bin/$app"
  echo "    type: symlink"
  echo "  - src: packaging/linux/$app.desktop"
  echo "    dst: /usr/share/applications/$app.desktop"
  echo "    file_info: { mode: 0644 }"
  echo "  - src: $staged/README.md"
  echo "    dst: /usr/share/doc/$app/README.md"
  echo "overrides:"
  echo "  deb:"
  echo "    depends:"
  # dpkg-shlibdeps separates the packages with ", ".
  printf '%s\n' "$deb_depends" | tr ',' '\n' | sed 's/^ *//; s/^/      - "/; s/$/"/'
  echo "  rpm:"
  echo "    depends:"
  printf '%s\n' "$rpm_depends" | sed 's/^/      - "/; s/$/()(64bit)"/'
} > "$work/nfpm.yaml"

nfpm package --config "$work/nfpm.yaml" --packager deb --target "$out/$app-$version-linux-x86_64.deb"
nfpm package --config "$work/nfpm.yaml" --packager rpm --target "$out/$app-$version-linux-x86_64.rpm"
