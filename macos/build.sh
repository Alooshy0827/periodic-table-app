#!/bin/bash
# Local, ad-hoc signed macOS 26+ build. Keep only the archive in dist so
# Spotlight cannot pick up an unpacked application in the source tree.
set -euo pipefail
cd "$(dirname "$0")/.."
arch="$(uname -m)"
version="$(plutil -extract CFBundleShortVersionString raw macos/Info.plist)"
out="$(mktemp -d "${TMPDIR:-/tmp}/periodic-native.XXXXXXXX")"
trap 'rm -rf -- "$out"' EXIT
flags=(-parse-as-library -swift-version 5 -target "$arch-apple-macosx26.0" -j 6)
if [[ -n "${SWIFT_MODULECACHE_PATH:-}" ]]; then
  flags+=(-module-cache-path "$SWIFT_MODULECACHE_PATH")
fi
node macos/export.cjs "$out/elements.json"
cp macos/Atom.metal "$out/"
if [[ "${1:-}" == test ]]; then
  xcrun swiftc "${flags[@]}" -D VERIFY macos/*.swift macos/Tests/*.swift -o "$out/PeriodicTests"
  PT_RESOURCES="$out" "$out/PeriodicTests"
  exit 0
fi

bundle="$out/PeriodicTable.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" dist
cp macos/Info.plist "$bundle/Contents/"
cp "$out/elements.json" "$out/Atom.metal" assets/icon.icns "$bundle/Contents/Resources/"
xcrun swiftc "${flags[@]}" -O -whole-module-optimization macos/*.swift -o "$bundle/Contents/MacOS/PeriodicTable"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --strict --deep "$bundle"
archive="PeriodicTable-$version-LiquidGlass-$arch.zip"
ditto -c -k --norsrc --keepParent "$bundle" "$out/$archive"
unzip -tq "$out/$archive"
mv "$out/$archive" dist/
echo "Built dist/$archive"
