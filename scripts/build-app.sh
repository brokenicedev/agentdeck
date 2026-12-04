#!/usr/bin/env bash
# Builds AgentDeck from AgentDeck.xcodeproj and copies it to dist/AgentDeck.app
# (ad-hoc signature, for local use). For a signed and notarized DMG use scripts/release-dmg.sh.
# Usage: scripts/build-app.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:-release}" in
  release) CONFIG=Release ;;
  debug) CONFIG=Debug ;;
  *) echo "Usage: $0 [release|debug]" >&2; exit 1 ;;
esac

if [ ! -f AgentDeck/Assets.xcassets/AppIcon.appiconset/icon_1024.png ]; then
  echo "App icon missing — run: swift scripts/generate_app_icons.swift (master: ../icons/agentdeck-icon.png)" >&2
  exit 1
fi

DERIVED="build/local"
xcodebuild build \
  -project AgentDeck.xcodeproj \
  -scheme AgentDeck \
  -configuration "$CONFIG" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  -quiet

mkdir -p dist
rm -rf dist/AgentDeck.app
ditto "$DERIVED/Build/Products/$CONFIG/AgentDeck.app" dist/AgentDeck.app
echo "Created dist/AgentDeck.app"
