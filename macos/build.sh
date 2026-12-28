#!/bin/zsh
# Build the app and bundle it the way macOS expects: a .app with an Info.plist, signed ad-hoc so it runs locally.
# No Xcode project file: the Swift package is the source of truth, and this script assembles the bundle around it.
# The tool itself is bundled in Contents/Resources/fdb/ (D1), so the app runs without a checkout.
# For local debugging — CI packages the app with standard steps of its own (.github/workflows/package-app.yml).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/FDB.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/fdb"
cp .build/release/FDBApp "$APP/Contents/MacOS/FDBApp"
cp FDB.icns "$APP/Contents/Resources/FDB.icns"
cp ../fuck_data_brokers.py "$APP/Contents/Resources/fdb/fuck_data_brokers.py"
cp -R ../src "$APP/Contents/Resources/fdb/src"
find "$APP/Contents/Resources/fdb" -name __pycache__ -type d -prune -exec rm -rf {} +
sed "s/__VERSION__/$(git -C .. describe --tags --always 2>/dev/null || echo dev)/" Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Open it with:  open $APP"
