# PadPDF 项目交接说明（Handoff Prompt）

> 这份文档面向接手本项目的开发者或 AI。它记录了项目的目标、历史、架构、已修复的问题、当前状态和后续建议。读完这份文档，你应该能独立继续开发。

---

## 1.2 接手状态

1.2 已在本地构建，包含按页提取、奇偶页范围和导出修复。新代码入口是
`Sources/PageExport.swift` 和 `Sources/PDFExtract.swift`。本次变更见
[CHANGELOG.md](CHANGELOG.md)，回归测试见 [tests/test_exports.py](tests/test_exports.py)。
下文记录 1.1 发布时的架构和历史验证结果。

## 0. 一句话交接

PadPDF 是一个 macOS 原生应用，用来调整 PDF 页面白边；核心特点是**只改页面框（CropBox / MediaBox），不重新渲染内容**，采用纯增量追加写回，因此原文件字节不变、内存占用与文件大小无关。当前版本 1.1，已开源并发布到 GitHub，代码在 `PadPDF-github/`，仓库 https://github.com/llfne/PadPDF ，Release https://github.com/llfne/PadPDF/releases/tag/v1.0.0 。项目从零开始、全部由 AI 在本机编写、构建、验证并推送。

## 1. 项目目标与由来

用户的需求演化路径：

1. 最初想要一个像 GitHub 上 pdfCropMargins 那样能调整 PDF 白边、且不重新渲染的免费工具。
2. 先在浏览器方案上做了 `pdfcrop-ui`（Python + PyMuPDF + 本地 HTML 服务），支持批量、绝对毫米边距、2 GB 大文件增量处理。
3. 后来用户要求做成真正的 macOS 软件、打包 DMG、开源到 GitHub，并且不要 HTML。
4. 于是从头用 SwiftUI + PDFKit 写了原生 App：PadPDF。
5. 又根据 PDFPatcher（wmjordan/PDFPatcher）的功能思路，补了批量、统一页面尺寸等特性。
6. 多轮迭代中修复了若干真实 bug（见第 5 节）。

## 2. 当前交付物

- **源码目录**：`PadPDF-github/`（唯一有效项目目录，已初始化 git，工作区干净）
- **仓库**：https://github.com/llfne/PadPDF （main 分支，4 个提交）
- **Release**：https://github.com/llfne/PadPDF/releases/tag/v1.0.0 （附件 PadPDF-1.0.0.dmg，1.09 MB）
- **bundle id**：`com.llfne.padpdf`
- **版本**：CFBundleShortVersionString = 1.1，CFBundleVersion = 2
  （版本号唯一来源是 `Resources/Info.plist`，`scripts/build.sh` 从那里读取，别再手改脚本）
- **最低系统**：macOS 13.0，通用二进制（arm64 + x86_64）
- **许可**：MIT，Copyright (c) 2026 llfne

构建方式：

```bash
cd PadPDF-github
bash scripts/build.sh
# 产物：build/PadPDF.app、dist/PadPDF-1.0.0.dmg
```

只需要 macOS 13+ 和 Command Line Tools，`xcode-select --install` 即可；不需要 Xcode、Homebrew、Python 或任何第三方库。

## 3. 架构

项目分成两层，彼此解耦：

### 3.1 PDF 引擎（纯 Foundation，无 UI 依赖）

- `PDFObjects.swift`：PDF 对象模型（name / number / string / array / dict / ref）
- `PDFLexer.swift`：词法分析器
- `PDFParser.swift`：递归下降对象解析
- `PDFSerialize.swift`：对象序列化
- `PDFFile.swift`：xref 链、传统 xref 表、xref 流、`/Prev` 增量链读取
- `PDFObjectsRead.swift`：间接对象、对象流（ObjStm）、流解码（Flate / ASCIIHex / ASCII85）、Predictor
- `PDFPages.swift`：页面树遍历、继承的 MediaBox / CropBox
- `PDFPageRotation.swift`：继承的 `/Rotate` 查找
- `PDFPredictor.swift`：PNG / TIFF predictor 还原
- `PageRotation.swift`：视觉方向 ↔ 未旋转方向映射（旋转页边距正确性的核心）
- `PDFWriter.swift`：增量追加写入器（表面层）
- `PDFWriterMargins.swift`：应用边距
- `PDFWriterUnify.swift`：统一页面尺寸
- `PDFWriterTail.swift`：xref 尾部写入（关键正确性点，见 5.4）
- `CropSpec.swift`：边距模型（top / right / bottom / left，单位 pt）
- `PDFWriteError.swift`：错误类型（加密文件拒绝等）

### 3.2 UI 层（SwiftUI + PDFKit）

- `PadPDFApp.swift`：App 入口、菜单、CLI 分流
- `AppDelegate.swift`：Finder「打开方式」、Dock 拖入、命令行 `open -a` 的多文件事件
- `CLI.swift`：`--info` / `--crop` 命令行接口
- `ContentView.swift`：主导航、侧栏、文件勾选、全选、工具栏（导出当前 / 批量导出）
- `EditorView.swift`：预览区 + 页码条 + 尺寸对照显示
- `PDFPreview.swift`：PDFKit 视图 + 可拖动裁剪框叠层、连续滚动、自动取景
- `InspectorPanel.swift`：边距输入、本页/全书内容、对称、归零、页面范围、统一尺寸
- `DocumentStore.swift`：文件队列、批量选择、导出进度、设置持久化（内存态）
- `BatchSheet.swift`：批量导出面板（文件列表、边距来源开关、进度、输出设置）
- `PDFDoc.swift`：文档模型（页数、尺寸、勾选状态、加密标记）

## 4. 核心实现原理

写入器以只读 mmap 打开源文件，解析页面树和 xref 链；对每个改动页面，在文件末尾追加一个新对象，只包含新的 `MediaBox` 和 `CropBox`；然后追加一段 xref 和一个 trailer，`/Prev` 指向旧交叉引用偏移。阅读器沿链查找，新值覆盖旧值。内容流（文字、图片、字体）一个字节都不会重写。

关键不变量：

1. **CropBox 必须落在 MediaBox 内**。加白边时 MediaBox 随之增大。
2. **未改动的对象必须沿用原 xref 里的偏移**，绝不能标为 free（见 5.4）。
3. **边距是绝对毫米数**，不是比例。A4 和 B5 各加 100 mm，最终宽度不同。
4. **旋转页的边距是视觉方向**，`/Rotate 90` 的“左边”是屏幕左边。
5. **加密文件必须拒绝**，不能尝试改写。

## 5. 开发过程中发现并修复的真实 bug（重要）

这些 bug 都是实测撞出来的，接手者不要“优化回退”这些修复：

### 5.1 旋转页方向全部错位
用四边分别为红/绿/蓝/黄的测试 PDF 对 0/90/180/270 四种旋转 × 四条边做 16 项渲染测试，最初只有 4/16 通过。根因是视觉方向到未旋转坐标系的映射写反。修正 `PageRotation.swift` 后 16/16 通过。

### 5.2 PDFKit 大文件内存爆炸
实测 0.4 GB 文件 PDFKit 重写时峰值内存 815 MB，按比例 2 GB 会吃约 4 GB。因此大文件不能走 PDFKit，必须走自写增量写入器。

### 5.3 统一尺寸会误删文件
导出流程是“克隆 → 统一尺寸 → 应用边距”，三步写同一个文件。`unifySizes` 在 src 与 dst 相同时会先删除 dst，导致文件丢失。加了 `inPlace` 参数修复。

### 5.4 xref 把未改动对象标 free，破坏页面树（最严重）
一次批量测试中，三个文件里有一个只增加了 16.8 pt 而非 283.5 pt，PyMuPDF 报 “non-page object in page tree”。查原始字节发现，xref 中把未改动对象（包括 Pages 节点、Contents）标成了 free，等于声明它们不存在。修复方案：未改动对象必须沿用原 xref 的 in-use 偏移，对象中原本压缩在 ObjStm 里的条目跳过、让读取器沿用旧表。修复后 5 个真实 PDF 全量回归通过。

### 5.5 加密文件静默产出坏文件
之前对有密码的 PDF 返回“改动 0 页”，但仍生成输出文件。`PDFFile.isEncrypted()` 检测 `/Encrypt` 后直接抛 `PDFWriteError.encrypted`，CLI 和 GUI 都会给出明确提示。

### 5.6 多文件 open -a 只载入第一个
系统可能连续多次回调 `application(_:openFiles:)`，原来每次直接派发导致互相覆盖。改为先把 URL 累积起来，下一轮 RunLoop 统一提交；store 未就绪时延迟重试。

### 5.7 批量导出不继承第一个文件的边距
用户明确要求“相对修改模式”：第一个文件右边加 10 cm，所有文件都右边加 10 cm。加了 `syncMarginsFromCurrent` 开关（默认开启），导出时所有目标文件使用当前文件的 spec。

### 5.8 预览不表现白边变化
原来 `autoScales = true` 只跟窗口缩放、不画新增白边、框跑出可视区。改为按“页面 + 边距”并集自动取景，新增白边画成白色纸张、原页面用虚线标出、裁掉部分压暗。

## 6. 验证记录

- 旋转矩阵：4 种旋转 × 4 条边 = 16/16 通过（渲染像素比对）
- 批量相对模式：3 个不同尺寸文件，当前文件右 +100 mm，三个文件都精确 +283.5 pt
- 5 个真实 PDF（12 / 337 / 22 / 7 / 21 页）四边各 +10 mm：页数不变、尺寸 +56.7 pt、`CropBox` 越界 0、pypdf strict 可解析、文字逐字一致
- 1.5 GB 合成 PDF：0.04 s、峰值内存 6 MB
- 干净环境测试：`env -i`、隔离 HOME、PATH 仅 `/usr/bin:/bin`，GUI 启动与 CLI 导出均正常
- 每次发布前 `bash scripts/build.sh` 全量重建，产出 universal 二进制

### 1.1 追加的回归（2026-12）

- 把 xref 尾部逻辑合并成单一实现后，用一份手工构造的 3 页传统 xref PDF 做往返：
  四边各 +10 mm → 3 页全部从 595.3×841.9 变为 652.0×898.6 pt（+56.7 pt，与既有记录一致），
  负向裁剪 -5 mm 同样按预期收缩。
- 用自写的严格 xref 校验脚本逐条核对：每条 in-use 条目的偏移处确实是「N G obj」、
  `/Prev` 链可回溯到原始文件、无孤立条目。输出通过。
- 该脚本是临时工具，未入库；若后续要建 XCTest，可以直接把它翻译成单元测试。

## 7. 已知限制与后续建议

- 未做 Apple notarization：ad-hoc 签名，别人首次打开会看到 Gatekeeper 警告。README 已写解决办法。彻底解决需购买 Apple 开发者账号（$99/年）并做公证。
- CI workflow 已移除：因为所用 token 缺少 workflow scope。若需要 Actions 自动构建，重新加 `.github/workflows/build.yml` 并用带 workflow 权限的 token。
- `PUSH.md` 已在 1.1 更新，删除了已移除的 CI 章节。
- `dist/` 与 `build/` 不入库，发布包需要本地重新构建。
- 尚未建立自动化测试套件；目前靠 CLI + Python 脚本人工验证。建议后续补上 XCTest。
- 应用设置（边距、范围等）只存在内存中，重启后不保留。

## 7.5 iOS / iPadOS 版（1.1 新增，已编译通过）

### 现状

源码、工程、配置齐备，**已在 Xcode 27.2 / iOS 27.2 SDK 上编译通过**：

- 模拟器（Debug）：`BUILD SUCCEEDED`，产物为 x86_64 + arm64 胖二进制。
- 真机（Release）：`BUILD SUCCEEDED`。
- 产物 Info.plist 核对通过：`MinimumOSVersion = 16.0`、`UIFileSharingEnabled = true`、
  `LSSupportsOpeningDocumentsInPlace = true`、`UIDeviceFamily = [1, 2]`（iPhone + iPad）。

**已在 iPad 模拟器（iPad Pro 13-inch M5 / iPadOS 27.2）上实际跑通**：

1. 启动 → 空状态正常显示。
2. 载入 3 页 A4 PDF → 列表显示「3 页 · 210.0 × 297.0 mm」，页面尺寸换算正确。
3. 进入编辑器 → 预览正常、翻页条正常、右侧边距面板布局正常（iPad 分栏）。
4. 点「本页内容」→ 自动算出 上 -40.6 / 右 -79.8 / 下 -139.4 / 左 -21.2 mm，预览实时更新。
5. 点「导出」→ 分享面板弹出，生成 `sample_cropped.pdf`。
6. 用命令行读回导出文件：3 页，`CropBox` 由 `0,0,595.3,841.9`
   收缩为 `60,395,369.1,726.7`——正是墨迹边界，说明取内容与写页面框这条路是通的。

### 模拟器阶段抓到并修掉的真 bug

**预览上下颠倒**。`PDFPagePreview` 把 PDFKit 的内容直接画进 UIKit 视图，
而 UIKit 原点在左上、y 向下，PDF 原点在左下、y 向上，导致整页倒置
（第一次截图里文字是镜像翻转的）。修法：在 CTM 里先做
`translateBy(0, height)` + `scaleBy(1, -1)` 翻转，之后统一按 PDF 空间思考；
「裁掉部分压暗」的上下两条也要按 y 向上的语义重排（`cutAbove`/`cutBelow`）。
**这个问题只靠编译和语法检查永远发现不了，必须真的把界面跑起来看。**

### 本机独有的构建限制（换机器不会遇到）

1. 写代码这台机器的命令行环境禁止 `sandbox-exec`，而 Swift 宏（`@State` 等）要靠
   `swift-plugin-server` + sandbox 启动。表现为诡异的
   `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found`。
   绕过办法是加 `OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'`。
   **这个开关没有写进工程**——工程文件的 `OTHER_SWIFT_FLAGS` 保持默认，
   正常机器上不需要它。只有命令行构建受限环境时才加。
2. `~/Library/Developer/Xcode/DerivedData` 不可写，需要
   `-derivedDataPath ./.xcbuild`（已在 `.gitignore` 里）。
3. 模块缓存也要显式指向工程内：
   `CLANG_MODULE_CACHE_PATH` / `SWIFT_MODULECACHE_PATH` 指向 `./.tmpdir`。

### 结构

- `SourcesIOS/`：`PadPDFIOSApp.swift`（入口 + 文档列表）、`IOSDocumentStore.swift`
  （Documents 队列、导入、导出）、`EditorScreen.swift`（编辑器）、
  `PDFPagePreview.swift`（单页 Core Graphics 预览，不用 PDFView）、
  `IOSExportOptions.swift`。
- `Sources/` 里 19 个文件参与 iOS 编译，全部只依赖 Foundation / PDFKit。
  macOS 的 AppKit 界面文件一律不加入 iOS target。
- 注意：为了让两边各有 `@main` 入口又不同名，iOS 入口叫 `PadPDFIOSApp.swift`
  （macOS 的叫 `PadPDFApp.swift`）。改名时记得同步改 pbxproj。

### 已验证的引擎行为（iOS 编译链下）

用同一批共用源码在 iOS SDK 下编译并做了往返测试：2 页 PDF、四边各 +72 pt，
输出仍是 2 页、`CropBox` 由 `0,0,595,842` 变为 `-72,-72,667,914`；
「先 clone 再就地 applyMargins」这条 iOS 导出路径也通过（改动 1 页，页面树完好）。

### 待办

1. 装 iOS Simulator runtime（Xcode → Settings → Components），跑一遍
   导入 → 调边距 → 导出 → 确认副本出现在 Documents。
2. 真机验证「文件」App 里能拖入、能原位打开。
3. 叠层拖拽裁剪框（macOS 版有，iOS 版目前只有数值输入）尚未实现。
4. 批量导出（多选）尚未实现，目前一次一个文件。
5. `SourcesIOS/EditorScreen.swift` 里的 `Store` 是 `@EnvironmentObject`，
   但目前只有 `EditorScreen` 用到 status 文案——如果以后要加全局进度条，记得
   把 `IOSDocumentStore` 提升到根视图注入。

## 8. Git 状态（截至 1.1 发布）

- 仓库：https://github.com/llfne/PadPDF
- 分支：main，与 origin/main 同步
- 提交（最新在前）：
  - `5617b67` Release 1.1: iOS/iPadOS support and xref writer cleanup ← 当前 HEAD
  - `d693fbc` Add comprehensive handoff document for future maintainers
  - `094ef51` Remove CI workflow (requires workflow scope on the token)
  - `8c4630b` Rewrite README with feature walkthrough and clean screenshot
  - `3664b12` Add push guide
  - `9458774` Initial commit: PadPDF 1.0.0
- tag：v1.0.0、v1.1（均已推送）
- Release：https://github.com/llfne/PadPDF/releases/tag/v1.1
  附件 `PadPDF-1.1.dmg` 1,142,266 字节，已验证可下载（HTTP 200）
- `.gitignore` 排除 build/、dist/、*.dmg、*.app/、DerivedData/、.xcbuild/、.tmpdir/
- GitHub 凭证：classic PAT 存于 `~/.git-credentials`（权限 600），有效期至 2027-01-01，权限 repo

## 9. 清理状态

- 旧副本 `padpdf/` 已删除，唯一项目目录为 `PadPDF-github/`
- 浏览器版 `pdfcrop-ui`（`bin/pdfcrop`、`bin/pdfcrop-ui`、`tools/pdfcrop-ui/`、`.venv-pdfcrop/`）是上一阶段产物，与 PadPDF 无关；是否保留由用户决定
- 临时测试文件、构建产物已清理；仓库工作区干净

## 10. 接手后第一件事

1. `cd PadPDF-github && bash scripts/build.sh`，确认能构建。
2. 打开 `build/PadPDF.app`，拖入一个 PDF，确认界面与裁剪框正常。
3. 如果要改引擎，先读第 4、5 节的不变量和 bug 记录，避免踩回同样的坑。
4. 如果要发新版：更新 `scripts/build.sh` 和 `Info.plist` 里的版本号 → 构建 → 打 tag → 用带 workflow 权限的 token 上传 Release 资产。
