#!/bin/bash
# Builds "Claude Account Switcher.app" in your Applications folder (no admin needed).
# Double-click this file. If macOS says it can't be opened, right-click it and choose Open.
set -euo pipefail
cd "$(dirname "$0")"

APP_DIR="$HOME/Applications"
APP="$APP_DIR/Claude Account Switcher.app"
mkdir -p "$APP_DIR"
rm -rf "$APP"

osacompile -o "$APP" "Claude Account Switcher.applescript"
cp claude-switch.sh "$APP/Contents/Resources/claude-switch.sh"
chmod +x "$APP/Contents/Resources/claude-switch.sh"

# Our own icon (not Claude's logo).
ICON=""
[ -f icon.icns ] && ICON="icon.icns"
[ -z "$ICON" ] && [ -f ../icons/icon.icns ] && ICON="../icons/icon.icns"
if [ -n "$ICON" ]; then
  cp "$ICON" "$APP/Contents/Resources/applet.icns"
  touch "$APP"
fi

# Built on this Mac, so clear any download quarantine flag.
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true

echo ""
echo "Installed: $APP"
echo "Open it from Launchpad, Spotlight (type \"Claude Account\") or drag it to your Dock."
open -R "$APP"
