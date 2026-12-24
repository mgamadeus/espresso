#!/bin/bash
# Builds Espresso.app into build/app.noindex/ (a folder Spotlight skips) and runs the self-test.
#   scripts/build-app.sh              for this Mac: own architecture, no signed timestamp
#   RELEASE=1 scripts/build-app.sh    for Apple's notary service: Apple silicon and Intel, hardened runtime, timestamp
# CODESIGN_IDENTITY names an identity in the keychain; default: the first "Developer ID Application".
set -euo pipefail
cd "$(dirname "$0")/.."
archs=(--arch "$(uname -m)"); [ -z "${RELEASE:-}" ] || archs=(--arch arm64 --arch x86_64)
swift build -c release "${archs[@]}"
binary="$(swift build -c release "${archs[@]}" --show-bin-path)/Espresso"
"$binary" --self-test

app="build/app.noindex/Espresso.app"; logo="design/logo"; icon="build/icon"
version="$(cat VERSION)"
build="$(git rev-list --count HEAD)"
commit="$(git rev-parse --short HEAD)"; [ -z "$(git status --porcelain)" ] || commit="$commit+"
rm -rf build/app.noindex/Espresso.app build/icon
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icon"
cp "$binary" "$app/Contents/MacOS/Espresso"
# Absolute paths: actool's background service resolves relative ones against the folder it was started in.
xcrun actool "$PWD/$logo/Espresso.icon" --compile "$PWD/$icon" --app-icon Espresso --platform macosx \
    --minimum-deployment-target 14.4 --output-partial-info-plist "$PWD/$icon/partial.plist" >"$icon/actool.plist" \
    || { cat "$icon/actool.plist" >&2; exit 1; }
cp "$icon/Assets.car" "$icon/Espresso.icns" "$logo/menu-active.svg" "$logo/menu-inactive.svg" "$app/Contents/Resources/"
sed -e "s/@VERSION@/$version/" -e "s/@BUILD@/$build/" -e "s/@COMMIT@/$commit/" support/Info.plist.in > "$app/Contents/Info.plist"
plutil -lint -s "$app/Contents/Info.plist"

identity="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | awk '{print $2}')}"
timestamp=--timestamp=none; [ -z "${RELEASE:-}" ] || timestamp=--timestamp
codesign --force --options runtime "$timestamp" --sign "${identity:--}" "$app"
codesign --verify --deep --strict "$app"
echo "Built: $PWD/$app ($version, build $build, $commit)"
