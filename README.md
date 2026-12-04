# PadPDF

PadPDF 是一款在 Mac、iPad 和 iPhone 上本地运行的 PDF 页面工具。打印讲义时，你可以只给奇数页留出装订边；整理教材时，也可以把某一章单独存成 PDF。两种操作都保留原稿中的文字、矢量图形和扫描图像，结果另存为副本。

**[下载 macOS 版](https://github.com/llfne/PadPDF/releases/download/v1.2/PadPDF-1.2.dmg)** · [iPhone / iPad 未签名 IPA](https://github.com/llfne/PadPDF/releases/download/v1.2/PadPDF-1.2-unsigned.ipa) · [1.2 更新说明](https://github.com/llfne/PadPDF/releases/tag/v1.2)

<p align="center">
  <img src="docs/screenshot.png" width="920" alt="PadPDF 桌面编辑器，正在预览印刷手册第 2 页增加 10 毫米左边距后的效果">
</p>

## 用 PadPDF 做什么

| 我想做的事 | 在应用中怎么做 |
| --- | --- |
| 给双面打印的讲义留装订边 | 选择「调整页面」，将左边距设为 `+10` mm，页面范围选「奇数页」。其余页保留原尺寸。 |
| 裁去扫描件的白边 | 在 Mac 预览上拖动裁剪框，或输入负边距。也可以用「贴合内容」按本页或全书的内容边界计算边距。 |
| 把几页资料单独发给别人 | 选择「提取页面 → 指定页」，输入 `2,5-8`。导出的 PDF 共 5 页，顺序与原稿一致。 |
| 只把一页改成 A4 | 翻到目标页，开启「统一页面尺寸」，选择 A4 和「当前页」。需要额外留白时，可以同时设置边距。 |
| 一次处理一批文件 | 在 Mac 侧栏勾选文档，打开「批量导出」。各文件可以沿用自己的边距，也可以统一采用当前文件的设置。 |

## 原稿与导出副本

**调整页面**会复制原文件，在副本末尾追加新的页面框。页面内容流、字体和图像沿用原稿。边距以毫米计，正数增加留白，负数裁切。裁切只改变可见区域，框外内容仍在文件中，敏感信息需要使用专门的涂黑工具删除。

**提取页面**会建立新的 PDF，将选中页的正文、嵌入字体和图像资源写入其中。这项操作使用原始页面尺寸，文档书签、交互表单和页面批注不随副本导出。两种工具均要求输入未加密的 PDF。

默认文件名分别是 `原名_cropped.pdf` 和 `原名_pages.pdf`。Mac 默认存入「下载/PadPDF」，可在编辑器底部更改目录。iPhone 和 iPad 将副本存入「文件」App 中的 PadPDF 文件夹，导出后可以直接分享。

## 安装

- **macOS 13 及以上**　打开 DMG，将 PadPDF 拖到「应用程序」。同一安装包支持 Apple 芯片和 Intel Mac。当前发行包采用 ad-hoc 签名，尚未经过 Apple 公证。
- **iOS / iPadOS 16 及以上**　IPA 需使用自己的证书签名后安装。有 Xcode 的用户也可以打开工程直接构建。详见[移动端构建与安装说明](SourcesIOS/README.md)。

## 命令行

Mac 应用内置同一套页面工具。以下命令使用安装到「应用程序」的版本。

```bash
PADPDF="/Applications/PadPDF.app/Contents/MacOS/PadPDF"

# 查看页数与页面尺寸
"$PADPDF" --info notes.pdf

# 只给奇数页增加 10 mm 左边距
"$PADPDF" --crop notes.pdf notes-print.pdf --pages odd --left 10

# 将第 2 页和第 5 至 8 页提取为一个文件
"$PADPDF" --extract notes.pdf chapter.pdf --pages 2,5-8
```

## 从源码构建

macOS 版使用 SwiftUI、PDFKit 和系统命令行工具。安装 Xcode Command Line Tools 后即可构建。移动版需要完整 Xcode。

```bash
git clone https://github.com/llfne/PadPDF.git
cd PadPDF
bash scripts/build.sh       # 生成 macOS 应用和 DMG
bash scripts/build-ipa.sh   # 生成未签名 IPA
```

导出回归测试使用 Python 和 pypdf，覆盖指定页和奇偶页、嵌入中文字体、扫描图像、增量更新，以及导出失败时的文件保护。运行方法见[贡献指南](CONTRIBUTING.md)。

[更新记录](CHANGELOG.md) · [MIT 许可证](LICENSE)
