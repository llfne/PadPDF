# PadPDF

<p align="center">
  <img src="docs/screenshot.png" width="820" alt="PadPDF 界面">
</p>

<p align="center">
  <b>调整 PDF 白边，不重新渲染。</b><br>
  原生 macOS 应用 · SwiftUI + PDFKit · 无第三方依赖 · MIT
</p>

---

## 为什么需要它

调整 PDF 的页边距，通常只有两条路，都不理想：

**用预览裁剪**：PDFKit 会把整份文档重写一遍。文件越大，内存占用越高，几百 MB 的扫描件就可能卡死。

**跑 Ghostscript / PyMuPDF**：页面被重新渲染，画质可能下降，文字也可能不再是可选中的矢量。

PadPDF 走第三条路：**只改页面框**（`CropBox` / `MediaBox`），并且用纯追加的方式写回——原文件一个字节都不动，改动的页面字典和新的交叉引用表追加在文件末尾。内容流从未被重写，所以文字照常可以选中、字体不会丢失，**内存占用与文件大小无关**。

## 核心特性

### 边距：正负号就是方向

输入毫米数，正数是往外加白边，负数是往里裁。上下左右四个方向独立设置，也可以直接在预览上拖框。

### 所见即所得

加了白边，画面会跟着变小，让你看见**整张新纸**，而不是一个框跑出屏幕外：

- 新增的白边画成真正的白纸
- 原页面用虚线标出来
- 裁掉的部分压暗
- 底栏显示 `原尺寸 → 调整后 (+变化量)`

### 旋转页也对

`/Rotate 90` 的扫描页，"左边"指的是你在屏幕上看到的左边，不是未旋转坐标系的左边。四种旋转角度、四条边，16 种组合全部经过渲染验证。

### 绝对，不是比例

同一套毫米数套到每一页。A4 页和 B5 页各加左侧 100 mm，最终宽度不同——这正是印刷和装订需要的行为。

### 批量导出（相对模式）

勾选多个文件，默认让它们**都继承当前文件的边距**：当前文件设成"右 +10 cm"，其余每个文件也是右 +10 cm，各自按自己的页面尺寸计算。带实时进度条，失败的文件单独报告并自动清理半成品。

### 大文件不崩

实测 **1.5 GB** 的 PDF：0.04 秒完成，峰值内存 **6 MB**。因为只追加，内存占用与文件体积无关。

### 应对真实世界的 PDF

能处理传统 xref 表、PDF 1.5+ 的 xref 流、对象流、PNG/TIFF predictor，以及已经带增量更新的文档。加密文件会被明确拒绝，而不是产出损坏的文件。

## 兼容性验证

拿真实文件测过，覆盖了几种难缠的结构：

| 文件 | 结构 | 页数 | 结果 |
|---|---|---|---|
| 教材扫描件 | 对象流 + xref 流 | 337 | 通过 |
| 培养方案 | 已有增量更新 | 22 | 通过 |
| 习题册 | 传统 xref 表 | 12 | 通过 |
| 登记表 | 传统 xref 表 | 7 | 通过 |
| 实验文档 | 传统 xref 表 | 21 | 通过 |

每个都验证了：页数不变、`CropBox` 始终落在 `MediaBox` 内、`pypdf` 严格模式可解析、文字逐字比对一致。

## 安装

从 [Releases](../../releases) 下载 `.dmg`，打开后把 PadPDF 拖进「应用程序」。

> **关于安全提示**：本项目使用 ad-hoc 签名，未做 Apple 公证。首次打开时系统会提示"无法验证开发者"。右键点击应用选择「打开」，或在终端执行：
>
> ```bash
> xattr -d com.apple.quarantine /Applications/PadPDF.app
> ```
>
> 从源码自行构建不会出现这个提示。

## iOS / iPadOS 版

同一套 PDF 引擎，外加一套 iOS 专用界面（`SourcesIOS/`），目标 **iOS 16.0**，iPhone 与 iPad 通用。
工程文件：`PadPDFMobile.xcodeproj`。构建需要 Xcode 14.1 以上。

```bash
xcodebuild -project PadPDFMobile.xcodeproj -scheme PadPDF \
  -destination 'generic/platform=iOS Simulator' build
```

文件往返方式（C 方案）：App 的 Documents 出现在「文件」App 的
「我的 iPhone / 我的 iPad → PadPDF」里，可直接拖入、原位打开；导出一律生成
`原名_cropped.pdf` 副本，不覆盖原件。细节见 [SourcesIOS/README.md](SourcesIOS/README.md)。

也可以打未签名 IPA：

```bash
bash scripts/build-ipa.sh    # 产物 dist/PadPDF-1.1-unsigned.ipa
```

> iOS 强制要求应用签名，**未签名 IPA 不能直接安装**，必须用 Sideloadly / AltStore
> 等工具注入自己的证书。本项目没有上架 App Store，也没有付费开发者账号。

## 从源码构建（macOS）

只需要 macOS 13+ 和命令行工具（`xcode-select --install`），**不需要 Xcode**。

```bash
git clone https://github.com/llfne/PadPDF.git
cd PadPDF
bash scripts/build.sh
```

产物：`build/PadPDF.app` 和 `dist/PadPDF-1.1.dmg`。

## 命令行

同一个二进制文件也提供命令行模式，方便写脚本：

```bash
# 查看页数和页面框
PadPDF --info input.pdf

# 每页左边加 10 cm
PadPDF --crop input.pdf output.pdf --left 100

# 四边各裁 5 mm
PadPDF --crop input.pdf output.pdf --top 5 --right 5 --bottom 5 --left 5
```

## 实现思路

```
Sources/
  PDFObjects.swift        对象模型
  PDFLexer.swift          词法分析
  PDFParser.swift         递归下降的对象解析
  PDFSerialize.swift      对象序列化
  PDFFile.swift           xref 链、传统表、xref 流、/Prev
  PDFObjectsRead.swift    间接对象、对象流、流解码
  PDFPages.swift          页面树遍历、继承的 MediaBox / CropBox
  PDFPageRotation.swift   继承的 /Rotate
  PDFPredictor.swift      PNG / TIFF predictor
  PDFResolve.swift        间接对象解引用
  PageRotation.swift      视觉方向 ←→ 未旋转方向 映射
  PDFWriter*.swift        增量追加写入器
  CropSpec.swift          边距模型
  PDFWriteError.swift     错误类型
  PadPDFApp.swift         SwiftUI 入口 + CLI
  AppDelegate.swift       Finder / Dock 打开事件
  CLI.swift               命令行模式
  ContentView.swift       侧栏 / 空状态
  EditorView.swift        预览 + 翻页
  PDFPreview.swift        PDFKit 视图 + 可拖动叠层
  InspectorPanel.swift    边距、范围、统一尺寸
  DocumentStore.swift     文件队列、导出
```

写入器以只读方式 `mmap` 打开源文件，解析页面树，然后为每个改动过的页面写一个新对象，只包含 `MediaBox` 和 `CropBox`。接着追加一段 `xref` 和一个 `/Prev` 指向旧交叉引用偏移的 trailer。阅读器沿链查找，新值生效。

未改动的对象必须沿用原 xref 里的偏移——这一点如果写错，页面树会被破坏（开发过程中踩过这个坑，已修复并加了回归测试）。

## 已知限制

- 扩大 `MediaBox` 只是加空白区域，不会移动已有内容
- 裁剪只是把框外的内容藏起来，并没有删除——任何人都可以把框改回去
- 加密的 PDF 会被拒绝（不支持解密）
- 未做 Apple 公证

## 许可证

[MIT](LICENSE)
