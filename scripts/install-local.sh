#!/bin/bash
# Puts Espresso into /Applications in place of the running one.
#   scripts/install-local.sh                 builds for this Mac and installs that
#   scripts/install-local.sh <Espresso.app>  installs this bundle, e.g. the notarised one from scripts/release.sh
#   … --login-item                           also switches "start at login" on
set -euo pipefail
cd "$(dirname "$0")/.."
source="" login=""
for argument in "$@"; do case "$argument" in --login-item) login=1 ;; *) source="$argument" ;; esac; done
[ -n "$source" ] || { scripts/build-app.sh; source="build/app.noindex/Espresso.app"; }
codesign --verify --deep --strict "$source"
for pid in $(pgrep -f "^/Applications/Espresso.app/Contents/MacOS/Espresso$" || true); do kill "$pid"; done
sleep 1.5
rm -rf /Applications/Espresso.app
ditto "$source" /Applications/Espresso.app
[ -z "$login" ] || /Applications/Espresso.app/Contents/MacOS/Espresso --login-item on
open /Applications/Espresso.app
echo "Installed: /Applications/Espresso.app ($(defaults read /Applications/Espresso.app/Contents/Info CFBundleShortVersionString))"
