# PadPDF 项目交接

更新于 2026-12-05。已发布版本为 **1.2（build 3）**，Mac、iPad 和 iPhone 共用 PDF 处理引擎。[GitHub 首页](https://github.com/llfne/PadPDF#readme) · [1.2 发布页](https://github.com/llfne/PadPDF/releases/tag/v1.2)

## 每轮优化后的交接约定

每次完成项目优化，都要在下方「优化记录」顶部新增一条带日期的记录，并随本轮改动一起提交。即使没有发布新版本，也要记录。写清本轮解决了什么问题、具体改了哪里、如何验证以及结果如何。有遗留问题或尚未验证的环节时，一并写明，方便下一位接手者继续。

## 优化记录

### 2026-12-05 · 更新 1.2 交接文档

更新了 1.2 发布状态、代码入口和样张复现命令，并建立每轮优化后的记录约定。已用 1.2 CLI 重新导出右侧增加 60 mm 的讲义，与仓库样张逐字节一致。下一步待验证真机 iPad 上从分享 PDF 到手写、保存和重新打开的完整流程。

## 产品方向

PadPDF 服务于无纸化学习。典型场景是老师的课件已经排满，学生想在原题旁推公式、在段落旁写批注。用户导入 PDF，给右侧或下方增加空白，再把副本送到自己惯用的笔记 App 手写。后续设计优先让人看清三个细节：空白加在哪一边、哪些页会变化、导出的副本在哪里。

按章提取、裁白边和 Mac 批量导出都服务于整理学习资料。打印和装订只是同一套边距能力的附带用途。GitHub 首页、截图和发行说明优先用真实课件展示学习流程。当前保留版本号 1.2；等功能、界面和稳定性都有大幅提升，再评估 2.0。

## 已交付

| 交付 | 接手时要知道的事 |
| --- | --- |
| 应用 1.2 | 标签 `v1.2` 对应 [`50c6c19`](https://github.com/llfne/PadPDF/commit/50c6c199e53400b27620cb1cc1b5c104f57e962f)。可按当前页、指定页或奇偶页扩边，也可提取选中页面。Mac 编辑器显示选中页数，支持批量处理和更改输出目录。[更新记录](CHANGELOG.md) |
| 安装包 | `PadPDF-1.2.dmg` 支持 macOS 13+、Intel 和 Apple 芯片，采用 ad-hoc 签名，尚未公证。`PadPDF-1.2-unsigned.ipa` 支持 iOS / iPadOS 16+，需自行签名。两个附件均已发布。[移动端安装说明](SourcesIOS/README.md) |
| GitHub 首页 | [`2b0a615`](https://github.com/llfne/PadPDF/commit/2b0a615de7e3187036587502b752e0fdf10d5802) 提交了新版 README、首图和两份样张。GitHub 仓库简介、主题和发布页标题也已同步；这三处在 GitHub 单独维护。1.2 安装包对应上面的版本标签。 |

首页用《切线的斜率》演示原题和手写推导并排的效果。[首图](docs/study-cover.png)中的紫色笔迹用于演示导出后的书写效果。[原始讲义](docs/examples/calculus.pdf)和[右侧留白版](docs/examples/calculus-notes.pdf)可直接下载；留白版由 1.2 实际导出，供读者自己试写。

## 代码入口

| 要改的行为 | 从这里读起 |
| --- | --- |
| 页码范围和导出安全 | [PageExport.swift](Sources/PageExport.swift) 集中解析范围、检查输入和输出是否指向同一文件，并在临时副本写入成功后提交结果。Mac、移动端和 [CLI](Sources/CLI.swift) 都走这一层。 |
| 给页面加白边 | [PDFWriterMargins.swift](Sources/PDFWriterMargins.swift) 调整页面框，[PageRotation.swift](Sources/PageRotation.swift) 把屏幕方向映射到 PDF 坐标。[PDFWriterTail.swift](Sources/PDFWriterTail.swift) 仅给变更对象写 xref 条目，沿 `/Prev` 复用其余对象。 |
| 提取章节 | [PDFExtract.swift](Sources/PDFExtract.swift) 按原稿顺序写入所选页，复用正文、嵌入字体和图像。提取使用原始页面尺寸，书签、交互表单和页面批注不会随副本导出。 |
| Mac 编辑和批量导出 | [InspectorPanel.swift](Sources/InspectorPanel.swift) 管理工具和范围，[PDFPreview.swift](Sources/PDFPreview.swift) 负责预览，[DocumentStore.swift](Sources/DocumentStore.swift) 和 [BatchSheet.swift](Sources/BatchSheet.swift) 管理队列与导出。 |
| iPad / iPhone 编辑和分享 | [EditorScreen.swift](SourcesIOS/EditorScreen.swift) 串起选页、边距、导出和分享。[PDFPagePreview.swift](SourcesIOS/PDFPagePreview.swift) 绘制预览，[IOSDocumentStore.swift](SourcesIOS/IOSDocumentStore.swift) 管理「文件」App 可见的文档。添加共享引擎文件时也要把它加入移动端 Xcode target。 |

改动写入器时，注意三个曾经出过问题的地方。旋转页的「右侧」按用户看到的方向计算；扩边后的 `MediaBox` 要包住 `CropBox`；未选中的页必须保留原尺寸。扩边在副本末尾追加页面对象，保留原文、字体和图像。负边距裁掉的区域仍在文件内，因此裁剪不能用于删除敏感信息。加密 PDF 会被拒绝。历次修复的复现细节，包括旋转矩阵、xref 空洞和移动端预览倒置，可查阅[历史交接记录](https://github.com/llfne/PadPDF/blob/50c6c199e53400b27620cb1cc1b5c104f57e962f/HANDOFF.md)。

## 从首页样张复现一次导出

在仓库根目录运行。Mac 构建需要 Xcode Command Line Tools；移动端用完整 Xcode 和 `bash scripts/build-ipa.sh`。Mac 与移动端的打包脚本分别读取 [Info.plist](Resources/Info.plist) 和 [Info-iOS.plist](Resources/Info-iOS.plist)；升版时也要核对[移动端工程](PadPDFMobile.xcodeproj/project.pbxproj)中的版本号与构建号。

```bash
bash scripts/build.sh
bin=build/PadPDF.app/Contents/MacOS/PadPDF
outdir="$(mktemp -d)"
"$bin" --crop docs/examples/calculus.pdf "$outdir/calculus-notes.pdf" --right 60
"$bin" --info "$outdir/calculus-notes.pdf"
cmp "$outdir/calculus-notes.pdf" docs/examples/calculus-notes.pdf
```

1.2 下，原稿为一页，尺寸为 320 × 300 pt；导出后为 490.1 × 300 pt，右侧增加 60 mm。2026-12-05 已用上述 CLI 重新导出，结果与仓库留白版逐字节一致。

## 验证进度与下一步

- **导出引擎**　1.2 发布时通过了 [7 项自动化回归](tests/test_exports.py)，覆盖增量写入、页序、中文字体、扫描图像、加密文件和失败时的文件保护。改引擎后，先构建 Mac 应用，再在装有 `pypdf` 的 Python 3 环境运行 `python3 tests/test_exports.py`。涉及旋转时，另外检查 0°、90°、180°、270° 下四条边的预览和导出方向。[贡献指南](CONTRIBUTING.md)
- **移动端**　1.2 已在 iPad 模拟器验证偶数页提取和分享。下一项有价值的真机验证，是在「文件」里导入首页样张，增加下边距，从分享菜单送到常用笔记 App，手写后重新打开，确认笔迹位置和原题对齐。
- **后续界面工作**　可先用同一页讲义对照 Mac 与 iPad：初次导入能否找到扩边入口，修改数值后能否一眼看见新增的空白。移动端目前按数值调边距、单文件导出；Mac 已有拖动裁剪框和多文件批量导出。
