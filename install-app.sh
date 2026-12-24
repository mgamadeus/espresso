#!/bin/bash
# Builds Espresso and installs it as /Applications/Espresso.app (replaces the running one).
#   ./install-app.sh --login-item   also switches "start at login" on
set -euo pipefail
cd "$(dirname "$0")"
./make-app.sh
for pid in $(pgrep -f "^/Applications/Espresso.app/Contents/MacOS/Espresso$" || true); do kill "$pid"; done
sleep 1.5
rm -rf /Applications/Espresso.app
ditto build/Espresso.app /Applications/Espresso.app
rm -rf build/Espresso.app
codesign --verify --strict --deep /Applications/Espresso.app
[ "${1:-}" != "--login-item" ] || /Applications/Espresso.app/Contents/MacOS/Espresso --login-item on
open /Applications/Espresso.app
echo "Installed: /Applications/Espresso.app"
