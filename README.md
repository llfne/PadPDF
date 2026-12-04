# PadPDF

![PadPDF · 给课件留出手写的地方。一页微积分讲义的右侧加宽了 60 毫米，紫色手写推导与原题并排。](docs/study-cover.png)

课件铺满了整页，一行公式却还没推完。PadPDF 可以把 PDF 的任意一边加宽，让题目和你的解题过程留在同一页。用 Mac、iPad 或 iPhone 准备好讲义，再回到平时用的笔记 App 里写。

**[下载 Mac 版](https://github.com/llfne/PadPDF/releases/download/v1.2/PadPDF-1.2.dmg)**　·　**[iPad / iPhone 安装说明](SourcesIOS/README.md#未签名-ipa)**　·　[查看 1.2 版本](https://github.com/llfne/PadPDF/releases/tag/v1.2)

## 拿这页讲义试一试

[打开原始讲义](docs/examples/calculus.pdf)　→　[打开右侧留白 60 mm 的 PDF](docs/examples/calculus-notes.pdf)

两份文件都是首图里的《切线的斜率》。把第二份导入笔记 App，就能在曲线旁边写出自己的解法。首图中的紫色笔迹示意写完后的效果，下载的样张留给你自己写。

## 给自己的课件加白边

1. **导入讲义。** 在 PadPDF 打开 PDF，选择「调整页面」。
2. **留出要写的位置。** 要在课件旁记笔记，把右边距设为 `+60 mm`。想在题目下方列算式，就增加下边距。四边可以单独调整，预览里能看到空白加在哪里。
3. **导出，开始写。** iPad 和 iPhone 可以从分享菜单把副本送到笔记 App。Mac 默认把副本放在「下载/PadPDF」里。

白边是 PDF 页面的一部分，换个阅读器也能看见。PadPDF 在设备上处理文件，原稿单独保留。扩边时文字和图形保持原来的大小，原本可搜索的文字仍然可搜索。

## 整理一门课的资料

| 学习时遇到的情况 | 在 PadPDF 里怎么做 |
| --- | --- |
| 只有几道大题需要演算空间 | 在「调整页面」选「指定页」，输入如 `3,7-9`，只给这些页增加下边距。 |
| 复习时只想带上某一章 | 选「提取页面」，输入章节页码，导出独立 PDF。提取会保留正文和图像，原有批注、表单和书签不会随之导出。 |
| 想给整学期的课件留一样宽的笔记栏 | 在 Mac 侧栏勾选多个文件，在「批量导出」里选「使用当前文件的边距」。 |

## 安装与构建

- **Mac · macOS 13 或更新版本。** 下载 DMG 后，将 PadPDF 拖到「应用程序」。同一安装包支持 Apple 芯片与 Intel。当前版本采用本地签名，尚未经过 Apple 公证。
- **iPad / iPhone · iPadOS / iOS 16 或更新版本。** 发布页提供未签名 IPA，安装前需要自行签名。有 Xcode 也可以从源码构建。[移动端安装指南](SourcesIOS/README.md)

<details>
<summary>Mac 命令行与源码构建</summary>

给课件右侧增加 60 mm，并将结果另存为副本：

```bash
"/Applications/PadPDF.app/Contents/MacOS/PadPDF" \
  --crop lecture.pdf lecture-notes.pdf --right 60
```

从源码构建 Mac 版需要 Xcode Command Line Tools，构建移动版需要完整 Xcode。

```bash
git clone https://github.com/llfne/PadPDF.git
cd PadPDF
bash scripts/build.sh       # macOS 应用与 DMG
bash scripts/build-ipa.sh   # 未签名 IPA
```

</details>

目前支持未加密的 PDF。[更新记录](CHANGELOG.md) · [贡献指南](CONTRIBUTING.md) · [MIT 许可证](LICENSE)
