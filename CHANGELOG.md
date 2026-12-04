# Changelog

## 1.2

- macOS、iOS / iPadOS 和 CLI 支持按原稿顺序提取页面，复用所选页的内容流和字体资源。桌面端支持批量提取。
- 增加奇数页、偶数页和严格页码检查。修复桌面「当前页」总是修改首页、指定范围无效时误改整本，以及统一尺寸忽略范围的问题。
- 桌面编辑器按工具分组，显示选中页数，支持直接选择输出目录。批量勾选、完成状态和失败原因与实际结果同步。
- 导出先写临时副本，成功后才提交。CLI 拒绝把原文件、其硬链接或符号链接用作目标。
- 增量写入保留对象代号，仅记录变更的交叉引用条目；读取流时按声明长度保留二进制字节。
- 导出回归可通过 `python3 tests/test_exports.py` 运行，需先构建 macOS 应用并安装测试依赖 pypdf。

## 1.1

### 修复

- **xref 尾部写入统一到一处实现**。此前 `writeIncremental`（命令行）自带一份
  xref 写入逻辑，与 `applyMargins` / `unifySizes` 用的 `writeTail` 是两套代码，
  空洞处理方式不一致，属于维护风险。现在三条写入路径共用
  `PDFWriterTail.writeTail`。
- 清掉 `writeIncremental` 里只赋值不读取的死变量。
- `PDFWriterTail` 补上「旧 xref 里也没有该对象号」的分支：跳过该号而不是静默落下，
  避免编号空洞导致子段头与条目数不符。

### 新增：iOS / iPadOS 版（已编译通过）

- 新增 `SourcesIOS/`：iOS 专用界面（文档列表、编辑器、单页预览、导出）。
- 新增 `PadPDFMobile.xcodeproj`：单 target，iOS 16.0，iPhone + iPad 通用。
- 新增 `Resources/Info-iOS.plist`：开启 `UIFileSharingEnabled` 与
  `LSSupportsOpeningDocumentsInPlace`，Documents 目录进入「文件」App，支持原位打开。
- 新增 `scripts/gen-ios-assets.py`：从 `AppIcon.icns` 生成 1024×1024 iOS 图标。
- 引擎层零改动复用：把 `PDFPage.inkBounds()` 从 `InspectorPanel.swift` 抽到
  `PDFPageInk.swift`，让 macOS 与 iOS 共用同一份取墨迹实现；
  `PDFDoc.swift` 去掉 `import AppKit` 后成为跨平台文件。
- 已在 Xcode 27.2 / iOS 27.2 SDK 上编译通过：模拟器 Debug 与真机 Release 均
  `BUILD SUCCEEDED`，产物 `MinimumOSVersion = 16.0`、`UIDeviceFamily = [1,2]`。
  已在 iPad Pro 13-inch 模拟器（iPadOS 27.2）上实际跑通：载入 → 调边距 → 导出，
  导出件 `CropBox` 正确收缩到内容边界。
- 修掉预览上下颠倒的 bug（UIKit 与 PDF 坐标系的 y 轴方向相反，缺一次 CTM 翻转）。
- 新增 `scripts/build-ipa.sh`：打未签名 IPA（`CODE_SIGNING_ALLOWED=NO` + Payload 打包），
  产物 arm64 设备二进制、`platform IOS`、`minos 16.0`。未签名包需自行注入证书，
  发布页同时提供 `PadPDF-1.1-unsigned.ipa` 与 `PadPDF-1.1.dmg`。

### 构建与文档

- 版本号改为单一来源：`scripts/build.sh` 直接读 `Resources/Info.plist`，
  不再需要两处手改。
- `README.md` 的实现思路清单补上遗漏的 `PDFResolve.swift`。
- `PUSH.md` 删除已移除的 GitHub Actions 章节与陈旧路径与打勾状态。

## 1.0.0

First public release.

### Features

- Adjust page margins on any PDF without re-rendering: only `CropBox` and
  `MediaBox` are rewritten, via a pure incremental append.
- Signed margins in millimetres — positive adds white space, negative crops in.
- Four independent edges (top / right / bottom / left), or drag the box directly on
  the preview.
- Rotation-aware: margins follow the visual orientation on pages carrying `/Rotate`.
- Fit-to-content: snap the box to the ink bounds of the current page or the whole
  document.
- Page scope: all pages, current page, or an explicit range such as `1-3,7`.
- Unify page size to A4 / A3 / A5 / B5 / Letter, with optional content scaling.
- Batch export: multiple PDFs, one margin setting, one click.
- Command line mode (`--info`, `--crop`).

### UI

- Smooth continuous scrolling between pages instead of page-by-page snapping.
- Tooltips on every toolbar and navigator control.
- Batch export sheet: pick files, choose between per-file margins or inheriting the
  current file's margins, live progress, per-file failure reporting, configurable
  output folder and filename suffix.

### Robustness

- Handles classic xref tables, PDF 1.5+ xref streams, object streams, PNG/TIFF
  predictors, and documents that already contain incremental updates.
- Constant memory regardless of file size — a 1.5 GB PDF is written in 0.04 s with
  a 6 MB peak RSS.
- The source file is never modified: output is a clone with appended revisions.
- Encrypted PDFs are detected and refused with a clear message rather than
  producing a corrupt file.
