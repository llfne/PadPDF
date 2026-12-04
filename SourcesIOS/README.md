# PadPDF iOS / iPadOS

同一套 PDF 引擎（`Sources/` 里只依赖 Foundation / PDFKit 的文件）加上 SwiftUI 界面，
目标 iOS 16.0，同时支持 iPhone 与 iPad。

## 目录

```
Sources/          与 macOS 共用，逐字复用，不做分支
SourcesIOS/       只属于 iOS 的界面与胶水代码
PadPDFMobile.xcodeproj
```

共用文件清单（全部只依赖 Foundation / CoreGraphics）：

- PDFObjects / PDFLexer / PDFParser / PDFSerialize
- PDFFile / PDFObjectsRead / PDFResolve / PDFPages
- PDFPageRotation / PDFPredictor
- PageRotation / CropSpec / PDFWriteError
- PDFWriter / PDFWriterTail / PDFWriterMargins / PDFWriterUnify
- PageExport / PDFExtract / PDFDoc / PDFPageInk

macOS 专属的 AppKit 代码（PDFPreview、InspectorPanel、ContentView、DocumentStore、
AppDelegate、BatchSheet、EditorView、CLI、PadPDFApp）不参与 iOS 编译。

## 构建

需要 Xcode 14.1 或更新（iOS 16 SDK）。已在 Xcode 27.2 / iOS 27.2 SDK 上验证：
模拟器 Debug 与真机 Release 均构建成功（`BUILD SUCCEEDED`）。

命令行：

```bash
xcodebuild -project PadPDFMobile.xcodeproj -scheme PadPDF \
  -destination 'generic/platform=iOS Simulator' build
```

真机需要在 Xcode 里登录 Apple ID 并选择 Team（免费账号即可，7 天有效期）。

## 未签名 IPA

`scripts/build-ipa.sh` 打出**未签名**的 `dist/PadPDF-1.2-unsigned.ipa`：

```bash
bash scripts/build-ipa.sh
```

做的事就是 `xcodebuild` 加 `CODE_SIGNING_ALLOWED=NO`，再把 `Payload/` 压成 zip。
产物是 arm64 设备二进制，`platform IOS`、`minos 16.0`。

**这个 IPA 不能直接安装**：iOS 强制要求应用签名，未签名包传到设备上会装不上。
必须用 Sideloadly / AltStore 等工具注入自己的证书；它不含
`embedded.mobileprovision`，所以也走不了 TestFlight / App Store。

## 安全作用域

iOS 用 `fileImporter` 拿到的 URL 必须在读取前调用
`startAccessingSecurityScopedResource()`，读完 `stopAccessing...`。
批量导出时每个源文件都要单独申请，别在循环外申请一次。
