#!/bin/zsh
# Notchly를 Release로 빌드해 배포용 DMG를 만든다(dist/Notchly-<버전>.dmg).
# - Apple Silicon·Intel 겸용(universal) 앱
# - 개발자 인증서 없이 임시(ad-hoc) 서명한다. 받은 사람은 처음 열 때 "그래도 열기"가 필요하다.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Notchly"
BUILD_DIR="build/Release.noindex"  # .noindex: Spotlight 검색에서 빠진다
DIST_DIR="dist"

echo "▶ 프로젝트 생성"
xcodegen generate --quiet

echo "▶ Release 빌드 (arm64 + x86_64)"
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release \
  -derivedDataPath "$BUILD_DIR" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  build -quiet

APP="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="$DIST_DIR/$APP_NAME-$VERSION.dmg"

echo "▶ 서명 확인"
codesign --verify --deep --strict "$APP"
lipo -archs "$APP/Contents/MacOS/$APP_NAME"

echo "▶ DMG 만들기"
STAGING=$(mktemp -d)
trap 'rm -rf "$STAGING"' EXIT
ditto "$APP" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"
mkdir -p "$DIST_DIR"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DMG" -quiet
hdiutil verify "$DMG" -quiet

echo "✔ 완료: $DMG ($(du -h "$DMG" | cut -f1))"
