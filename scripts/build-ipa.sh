#!/bin/bash
# 打未签名 IPA：xcodebuild 关掉签名 → Payload/ → zip
# 产物：dist/PadPDF-<版本>-unsigned.ipa
# 注意：未签名 IPA 无法直接安装，必须自行注入证书。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info-iOS.plist")"
DERIVED="$ROOT/.xcbuild"
APP="$DERIVED/Build/Products/Release-iphoneos/PadPDF.app"
OUT="$ROOT/dist/PadPDF-$VERSION-unsigned.ipa"

# 受限环境（禁止 sandbox-exec）需要这两个缓存路径，正常机器上设置也无害
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$ROOT/.tmpdir/clang}"
export SWIFT_MODULECACHE_PATH="${SWIFT_MODULECACHE_PATH:-$ROOT/.tmpdir/swift}"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$SWIFT_MODULECACHE_PATH"

echo "==> 构建 (arm64, Release, 不签名)"
xcodebuild -project "$ROOT/PadPDFMobile.xcodeproj" -scheme PadPDF \
  -destination 'generic/platform=iOS' -configuration Release \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build

if [[ ! -d "$APP" ]]; then
  echo "错误：找不到构建产物 $APP" >&2
  exit 1
fi

echo "==> 打包 Payload"
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
mkdir -p "$ROOT/dist"
rm -f "$OUT"
(cd "$STAGE" && zip -qry "$OUT" Payload)
rm -rf "$STAGE"

echo "==> 完成"
ls -lh "$OUT"
echo "提醒：这是未签名 IPA，必须注入证书后才能安装到设备。"
