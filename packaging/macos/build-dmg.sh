#!/usr/bin/env bash
# Build Launcher.app and a .dmg holding it, from a staged package tree.
#
#   packaging/macos/build-dmg.sh STAGED VERSION OUT PLATFORM
#
# STAGED is the folder the tar package is made from (bin/launcher, already
# stripped and ad-hoc signed, share/, README.md, INSTALL.md); VERSION the
# package version; OUT the folder launcher-VERSION-PLATFORM.dmg is written to.
# Run on macOS, from the repository root, with Homebrew's glfw, vulkan-loader
# and molten-vk installed: unlike the tar package, the app carries those
# libraries itself, so it needs nothing from Homebrew.
#
# Layout: Contents/MacOS/launcher is the program, and Contents/share its data
# (the program looks for share/ one level above its own folder).
# Contents/Frameworks holds the libraries, each loaded by
# @executable_path/../Frameworks, and Contents/Resources/vulkan/icd.d the
# MoltenVK driver manifest, where the Vulkan loader looks inside the app
# bundle it runs in. Everything is signed ad hoc: Apple silicon runs nothing
# unsigned, and without a Developer ID that is all the signing there is, so
# macOS still asks before opening a downloaded copy.
set -euo pipefail

staged="$(cd "$1" && pwd)"
version="$2"
mkdir -p "$3"
out="$(cd "$3" && pwd)"
platform="$4"

app_name=Launcher
program=launcher
identifier=dk.bracke.launcher

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/dmg/$app_name.app"
contents="$app/Contents"
frameworks="$contents/Frameworks"
mkdir -p "$contents/MacOS" "$frameworks" "$contents/Resources/vulkan/icd.d"

# The program, any toolchain library the tar package carried beside it
# (loaded from @executable_path), and its data.
cp -R "$staged/bin/." "$contents/MacOS/"
cp -R "$staged/share" "$contents/share"

brew_prefix="$(brew --prefix)"
real_path() { python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"; }

# Copy every Homebrew library a Mach-O file in the bundle loads into
# Frameworks, point the loading file at the copy, and do the same for the
# copies until nothing loads from Homebrew.
bundle_dependencies() {
  local file="$1" own dep base source
  own="$(basename "$file")"
  otool -L "$file" | tail -n +2 | awk '{ print $1 }' | while read -r dep; do
    base="$(basename "$dep")"
    [ "$base" = "$own" ] && continue
    case "$dep" in
      "$brew_prefix"/*) source="$dep" ;;
      @rpath/*)
        source="$brew_prefix/lib/$base"
        [ -e "$source" ] || continue
        ;;
      *) continue ;;
    esac
    if [ ! -e "$frameworks/$base" ]; then
      cp "$(real_path "$source")" "$frameworks/$base"
      chmod u+w "$frameworks/$base"
      install_name_tool -id "@executable_path/../Frameworks/$base" "$frameworks/$base"
      echo "bundled $base"
      bundle_dependencies "$frameworks/$base"
    fi
    install_name_tool -change "$dep" "@executable_path/../Frameworks/$base" "$file"
  done
}

bundle_dependencies "$contents/MacOS/$program"

# MoltenVK is not linked but loaded by the Vulkan loader, through the
# driver manifest: ship both, the manifest naming the library relative to
# itself.
molten="$(brew --prefix molten-vk)"
cp "$(real_path "$molten/lib/libMoltenVK.dylib")" "$frameworks/libMoltenVK.dylib"
chmod u+w "$frameworks/libMoltenVK.dylib"
install_name_tool -id "@executable_path/../Frameworks/libMoltenVK.dylib" "$frameworks/libMoltenVK.dylib"
bundle_dependencies "$frameworks/libMoltenVK.dylib"
manifest="$(ls "$molten"/etc/vulkan/icd.d/MoltenVK_icd.json "$molten"/share/vulkan/icd.d/MoltenVK_icd.json 2> /dev/null | head -1)"
if [ -z "$manifest" ]; then
  echo "build-dmg: MoltenVK's driver manifest was not found under $molten" >&2
  exit 1
fi
python3 - "$manifest" "$contents/Resources/vulkan/icd.d/MoltenVK_icd.json" << 'PY'
import json, sys
manifest = json.load(open(sys.argv[1]))
manifest["ICD"]["library_path"] = "../../../Frameworks/libMoltenVK.dylib"
json.dump(manifest, open(sys.argv[2], "w"), indent=4)
PY

# Nothing may still load from Homebrew.
leftover="$(find "$contents/MacOS" "$frameworks" -type f -exec otool -L {} + 2> /dev/null \
            | grep -E "^[[:space:]]+$brew_prefix/" || true)"
if [ -n "$leftover" ]; then
  echo "build-dmg: the app still loads libraries from Homebrew:" >&2
  echo "$leftover" >&2
  exit 1
fi

# The oldest macOS the program was built for, as the binary records it.
minimum="$(otool -l "$contents/MacOS/$program" | awk '/minos/ { print $2; exit }')"
short_version="$(printf '%s' "$version" | sed -E 's/^([0-9]+(\.[0-9]+){0,2}).*/\1/')"
cat > "$contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>$app_name</string>
  <key>CFBundleExecutable</key><string>$program</string>
  <key>CFBundleIdentifier</key><string>$identifier</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>$app_name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$short_version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>${minimum:-11.0}</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$contents/Info.plist"

# install_name_tool voided the signatures: sign each library, the program,
# then the bundle, inside out.
for library in "$frameworks"/*.dylib "$contents/MacOS"/*.dylib; do
  if [ -e "$library" ]; then
    codesign --force --sign - "$library"
  fi
done
codesign --force --sign - "$contents/MacOS/$program"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"

# The bundled program must start.
"$contents/MacOS/$program" --version

ln -s /Applications "$work/dmg/Applications"
hdiutil create -volname "$app_name $version" -srcfolder "$work/dmg" -ov -format UDZO \
  "$out/$program-$version-$platform.dmg"
