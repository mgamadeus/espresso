#!/bin/bash
# Builds Espresso for any Mac: both architectures, signed, checked by Apple's notary service, ticket attached.
#   NOTARY_PROFILE=<name> scripts/release.sh
# NOTARY_PROFILE names credentials in the keychain, stored once with: xcrun notarytool store-credentials <name>
# Result: build/release/Espresso-<version>.zip and checksums.txt. Raise VERSION and commit first.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${NOTARY_PROFILE:?NOTARY_PROFILE is required, see the head of this script}"
[ -z "$(git status --porcelain)" ] || { echo "commit first: a release names its commit" >&2; exit 1; }
RELEASE=1 scripts/build-app.sh
app="build/app.noindex/Espresso.app"; out="build/release"; version="$(cat VERSION)"
rm -rf build/release; mkdir -p "$out"
ditto -c -k --keepParent "$app" "$out/submit.zip"
result="$(xcrun notarytool submit "$out/submit.zip" --keychain-profile "$NOTARY_PROFILE" --wait --no-progress --output-format json)"
rm "$out/submit.zip"
if [ "$(plutil -extract status raw -o - - <<<"$result")" != Accepted ]; then
    echo "the notary service did not accept the app: $result" >&2
    xcrun notarytool log "$(plutil -extract id raw -o - - <<<"$result")" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    exit 1
fi
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$out/Espresso-$version.zip"
(cd "$out" && shasum -a 256 "Espresso-$version.zip" > checksums.txt)
echo "Released: $PWD/$out/Espresso-$version.zip"
