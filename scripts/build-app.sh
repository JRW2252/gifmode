#!/bin/zsh
# Builds build/gifmode.app (release, ad-hoc signed). Usage: scripts/build-app.sh [--install]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/gifmode"
APP="build/gifmode.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/gifmode"
cp Support/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x gifmode 2>/dev/null && sleep 1 || true
  rm -rf /Applications/gifmode.app
  cp -R "$APP" /Applications/
  open /Applications/gifmode.app
  echo "Installed to /Applications/gifmode.app"
fi
