# PadPDF iOS / iPadOS

同一套 PDF 引擎（`Sources/` 里 19 个只依赖 Foundation / PDFKit 的文件）加上 SwiftUI 界面，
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

## 安全作用域

iOS 用 `fileImporter` 拿到的 URL 必须在读取前调用
`startAccessingSecurityScopedResource()`，读完 `stopAccessing...`。
批量导出时每个源文件都要单独申请，别在循环外申请一次。
