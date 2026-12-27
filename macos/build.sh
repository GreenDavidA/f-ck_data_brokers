#!/bin/zsh
# Build the app and bundle it the way macOS expects: a .app with an Info.plist, signed ad-hoc so it runs locally.
# No Xcode project file: the Swift package is the source of truth, and this script assembles the bundle around it.
# For local debugging — CI packages the app with standard steps of its own (.github/workflows/package-app.yml).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/FDB.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/FDBApp "$APP/Contents/MacOS/FDBApp"
sed "s/__VERSION__/$(git -C .. describe --tags --always 2>/dev/null || echo dev)/" Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Open it with:  open $APP"
