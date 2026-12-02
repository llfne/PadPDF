#!/bin/bash
# PadPDF 构建脚本：编译 → 组装 .app → 生成 icns → 签名 → 打 DMG
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/PadPDF.app"
VERSION="1.0.0"
MIN_MACOS="13.0"

echo "==> 清理"
rm -rf "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 编译 (arm64 + x86_64)"
xcrun swiftc -O -parse-as-library \
  -sdk "$(xcrun --show-sdk-path)" \
  -target "arm64-apple-macosx$MIN_MACOS" \
  -o "$BUILD/PadPDF-arm64" \
  "$ROOT"/Sources/*.swift

if xcrun swiftc -O -parse-as-library \
  -sdk "$(xcrun --show-sdk-path)" \
  -target "x86_64-apple-macosx$MIN_MACOS" \
  -o "$BUILD/PadPDF-x86_64" \
  "$ROOT"/Sources/*.swift 2>/dev/null; then
  lipo -create "$BUILD/PadPDF-arm64" "$BUILD/PadPDF-x86_64" \
    -output "$APP/Contents/MacOS/PadPDF"
  rm -f "$BUILD/PadPDF-x86_64"
else
  echo "   (跳过 x86_64)"
  cp "$BUILD/PadPDF-arm64" "$APP/Contents/MacOS/PadPDF"
fi
rm -f "$BUILD/PadPDF-arm64"

echo "==> 资源"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
fi
# 本地化资源
if [[ -d "$ROOT/Resources" ]]; then
  for lproj in "$ROOT"/Resources/*.lproj; do
    [[ -d "$lproj" ]] && cp -R "$lproj" "$APP/Contents/Resources/"
  done
fi

echo "==> Info.plist"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

echo "==> ad-hoc 签名"
codesign --force --deep --sign - "$APP"

echo "==> 打 DMG"
STAGE="$BUILD/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/PadPDF-$VERSION.dmg" 2>/dev/null || true
hdiutil create -volname "PadPDF $VERSION" \
  -srcfolder "$STAGE" -ov -format UDZO \
  "$ROOT/dist/PadPDF-$VERSION.dmg" >/dev/null

echo "==> 完成"
ls -lh "$ROOT/dist/PadPDF-$VERSION.dmg"
