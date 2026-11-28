#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
mkdir -p .build/module-cache dist
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
staging="$(mktemp -d /private/tmp/keygrain-build.XXXXXX)"
trap 'rm -rf "$staging"' EXIT
app="$staging/Keygrain.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

for arch in arm64 x86_64; do
    xcrun clang -O2 -isysroot "$sdk" -target "$arch-apple-macosx14.0" \
        -c Support/AudioDecode.c -o "$staging/AudioDecode-$arch.o"
    xcrun swiftc -swift-version 6 -O -sdk "$sdk" -target "$arch-apple-macosx14.0" \
        -module-cache-path "$CLANG_MODULE_CACHE_PATH" -module-name Keygrain -parse-as-library \
        -import-objc-header Support/AudioDecode.h Sources/Keygrain/*.swift "$staging/AudioDecode-$arch.o" \
        -o "$staging/Keygrain-$arch"
done
xcrun lipo -create "$staging/Keygrain-arm64" "$staging/Keygrain-x86_64" -output "$app/Contents/MacOS/Keygrain"
xcrun swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" Support/MakeIcon.swift "$app/Contents/Resources/Keygrain.icns"
ditto --norsrc --noextattr Support/SoundPacks "$app/Contents/Resources/SoundPacks"
ditto --norsrc --noextattr Shared/Practice "$app/Contents/Resources/Practice"
cp Support/ThirdParty/stb_vorbis-LICENSE.txt "$app/Contents/Resources/"
cp Support/Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
xattr -cr "$app"
signing_dir="${KEYGRAIN_SIGNING_DIR:-$HOME/Library/Application Support/Keygrain/Signing}"
if [[ -n "${KEYGRAIN_SIGN_IDENTITY:-}" ]]; then
    codesign --force --sign "$KEYGRAIN_SIGN_IDENTITY" --timestamp=none "$app"
elif [[ -e "$signing_dir" ]]; then
    bash Support/SignLocally.sh "$app"
else
    codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"

ditto -c -k --keepParent --norsrc --noextattr --noacl "$app" "$staging/Keygrain.zip"
mv -f "$staging/Keygrain.zip" dist/Keygrain.zip
printf 'Built %s/dist/Keygrain.zip\n' "$PWD"
