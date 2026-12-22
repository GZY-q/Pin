#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
destination="${1:-$PWD/dist}"
app="$destination/Pin.app"
if [[ -e "$app" || -L "$app" ]]; then
    echo "目标已存在，请指定其他输出目录。$app" >&2
    exit 1
fi
mkdir -p .build "$destination"
stage="$(mktemp -d "$PWD/.build/bundle.XXXXXXXX")"
bundle="$stage/Pin.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$bundle/Contents/"
swift Tools/MakeIcon.swift "$stage"
iconutil --convert icns --output "$bundle/Contents/Resources/Pin.icns" "$stage/Pin.iconset"
xcrun swiftc -parse-as-library -Osize -whole-module-optimization -module-name Pin \
    -target arm64-apple-macos13.0 -Xlinker -no_adhoc_codesign -Xlinker -dead_strip \
    Sources/Pin/*.swift -o "$bundle/Contents/MacOS/Pin"
xcrun strip -x "$bundle/Contents/MacOS/Pin"
test "$(lipo -archs "$bundle/Contents/MacOS/Pin")" = arm64
codesign --sign "${SIGN_IDENTITY:--}" --options runtime --timestamp=none "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
mkdir "$app"
mv "$bundle/Contents" "$app/"
echo "$app"
