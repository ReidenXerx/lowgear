#!/bin/sh
# Builds Lowgear.app into ./build (Apple Silicon) and signs it ad hoc.
# Usage: scripts/bundle.sh [--install]   (--install copies it to /Applications)
set -eu
cd "$(dirname "$0")/.."
swift build -c release
BIN=$(swift build -c release --show-bin-path)/Lowgear
APP=build/Lowgear.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lowgear"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/" && /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true
codesign --force --sign - --timestamp=none "$APP"
echo "built $APP"
if [ "${1:-}" = "--install" ]; then
  pkill -x Lowgear 2>/dev/null && sleep 1 || true
  rm -rf /Applications/Lowgear.app && cp -R "$APP" /Applications/
  echo "installed /Applications/Lowgear.app"
fi
