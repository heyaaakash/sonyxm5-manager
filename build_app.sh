#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

version="$(cat VERSION)"
configuration="${CONFIGURATION:-release}"
output="${APP_OUTPUT_DIR:-dist/$version}"
mkdir -p "$output" .build/module-cache
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
stage="$(mktemp -d "$output/.packaging.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app_name="Sony XM5 Manager.app"
app="$stage/$app_name"
dmg="SonyXM5Manager-$version-universal.dmg"

build() {
    if [[ "${SWIFTPM_DISABLE_SANDBOX:-0}" == 1 ]]; then
        swift build --disable-sandbox "$@"
    else
        swift build "$@"
    fi
}

if [[ "$configuration" == release ]]; then
    build -c "$configuration" --arch arm64 --arch x86_64
    bin="$(build -c "$configuration" --arch arm64 --arch x86_64 --show-bin-path)"
    lipo -verify_arch arm64 "$bin/SonyXM5Manager"
    lipo -verify_arch x86_64 "$bin/SonyXM5Manager"
else
    build -c "$configuration"
    bin="$(build -c "$configuration" --show-bin-path)"
fi

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/SonyXM5Manager" "$app/Contents/MacOS/SonyXM5Manager"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
install -m 644 LICENSE "$app/Contents/Resources/LICENSE.txt"
install -m 644 Resources/SONY-PROTOCOL-LICENSE.txt "$app/Contents/Resources/SONY-PROTOCOL-LICENSE.txt"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"

swift Resources/RenderIcon.swift "$stage/icon.png"
mkdir "$stage/Headphones.iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$stage/icon.png" --out "$stage/Headphones.iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$stage/icon.png" --out "$stage/Headphones.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$stage/Headphones.iconset" -o "$app/Contents/Resources/Headphones.icns"

codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --deep --strict "$app"
plutil -lint "$app/Contents/Info.plist"
"$app/Contents/MacOS/SonyXM5Manager" --demo-verify-new > "$stage/smoke.json"

if [[ "${SKIP_DMG:-0}" != 1 ]]; then
    mkdir "$stage/image"
    ditto "$app" "$stage/image/$app_name"
    ln -s /Applications "$stage/image/Applications"
    hdiutil create -fs HFS+ -format UDZO -volname "Sony XM5 Manager" -srcfolder "$stage/image" "$stage/$dmg"
    hdiutil verify "$stage/$dmg"
    (cd "$stage" && shasum -a 256 "$dmg" > SHA256SUMS.txt)
fi

if [[ -d "$output/$app_name" ]]; then
    mv "$output/$app_name" "$stage/previous.app"
fi
if ! mv "$app" "$output/$app_name"; then
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$output/$app_name"; fi
    exit 1
fi
if [[ "${SKIP_DMG:-0}" != 1 ]]; then
    mv -f "$stage/$dmg" "$stage/SHA256SUMS.txt" "$output/"
fi
printf 'App bundle: %s/%s\n' "$output" "$app_name"
if [[ "${SKIP_DMG:-0}" != 1 ]]; then printf 'Disk image: %s/%s\n' "$output" "$dmg"; fi
