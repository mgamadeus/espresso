#!/bin/bash
# Builds Espresso.app (arm64) into build/ and signs it with the local "Developer ID Application" identity.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --arch arm64
binary="$(swift build -c release --arch arm64 --show-bin-path)/Espresso"
"$binary" --self-test
app="build/Espresso.app"; logo="design/logo"
commit="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
[ -z "$(git status --porcelain -- . 2>/dev/null)" ] || commit="$commit+"
build="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
rm -rf build/Espresso.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Espresso"
# App icon (Icon Composer package) and menu bar marks, as soon as they are in design/logo.
if [ -d "$logo/Espresso.icon" ]; then
    rm -rf build/icon; mkdir -p build/icon
    xcrun actool "$logo/Espresso.icon" --compile build/icon --app-icon Espresso --platform macosx \
        --minimum-deployment-target 14.4 --output-partial-info-plist build/icon/partial.plist >/dev/null
    cp build/icon/Assets.car build/icon/Espresso.icns "$app/Contents/Resources/"
fi
for mark in menu-active menu-inactive; do
    [ ! -f "$logo/$mark.svg" ] || cp "$logo/$mark.svg" "$app/Contents/Resources/"
done
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>Espresso</string>
    <key>CFBundleIconFile</key><string>Espresso</string>
    <key>CFBundleIconName</key><string>Espresso</string>
    <key>CFBundleIdentifier</key><string>net.gerdan.Espresso</string>
    <key>CFBundleName</key><string>Espresso</string>
    <key>CFBundleDisplayName</key><string>Espresso</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>$build</string>
    <key>EspressoCommit</key><string>$commit</string>
    <key>LSMinimumSystemVersion</key><string>14.4</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
identity="$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | awk '{print $2}')"
codesign --force --sign "${identity:--}" --timestamp=none "$app"
codesign --verify --strict "$app"
echo "Built: $PWD/$app"
