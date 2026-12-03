#!/bin/bash
# PadPDF 构建脚本：编译 → 组装 .app → 生成 icns → 签名 → 打 DMG
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/PadPDF.app"
# 版本号单一来源：直接读 Resources/Info.plist，避免两处手改不同步
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
if [[ -z "$VERSION" ]]; then
  echo "错误：无法从 Resources/Info.plist 读出 CFBundleShortVersionString" >&2
  exit 1
fi
MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$ROOT/Resources/Info.plist")"

# 用法：
#   bash scripts/build.sh          完整构建（编译 + app + DMG）
#   bash scripts/build.sh --app    只构建 .app，跳过 DMG
#                                 （在某些受限环境里 hdiutil 无法创建 APFS 镜像）
BUILD_DMG=1
if [[ "${1:-}" == "--app" ]]; then BUILD_DMG=0; fi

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

if [[ "$BUILD_DMG" -eq 0 ]]; then
  echo "==> 跳过 DMG（--app）"
  echo "==> 完成：$APP"
  exit 0
fi

echo "==> 打 DMG"
STAGE="$BUILD/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/PadPDF-$VERSION.dmg" 2>/dev/null || true

# hdiutil 在受限沙箱里会因为无法 newfs APFS 而失败，报错信息却是「目录非空」，
# 很容易被误读成代码问题。这里把真实原因说清楚。
if ! hdiutil create -volname "PadPDF $VERSION" \
     -srcfolder "$STAGE" -ov -format UDZO \
     "$ROOT/dist/PadPDF-$VERSION.dmg" > /tmp/padpdf-hdiutil.log 2>&1; then
  echo "错误：DMG 创建失败。" >&2
  tail -3 /tmp/padpdf-hdiutil.log >&2
  echo "  .app 已经构建好，可以直接使用：$APP" >&2
  echo "  常见原因：当前环境不允许 hdiutil 创建 APFS 镜像（沙箱/无 GUI 会话）。" >&2
  echo "  在正常的终端里重跑，或用 --app 只构建 .app。" >&2
  exit 1
fi

echo "==> 完成"
ls -lh "$ROOT/dist/PadPDF-$VERSION.dmg"
