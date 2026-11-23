#!/bin/zsh
# Notchly를 빌드하고 실행합니다. 이미 실행 중이면 종료 후 다시 띄웁니다.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild -project Notchly.xcodeproj -scheme Notchly -configuration Debug \
  -derivedDataPath build/DerivedData.noindex build -quiet

APP="build/DerivedData.noindex/Build/Products/Debug/Notchly.app"
pkill -x Notchly 2>/dev/null || true
sleep 0.3
open "$APP"
echo "실행: $APP"
