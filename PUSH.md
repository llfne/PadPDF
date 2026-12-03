# 推送到 GitHub

## 一、在 GitHub 上建仓库

打开 https://github.com/new

- **Repository name**：`PadPDF`
- **Description**：A native macOS app for adjusting PDF page margins without re-rendering
- **Public**
- **不要**勾选 "Add a README file"、"Add .gitignore"、"Choose a license"
  （本地已经都有了，勾了会产生冲突）

点 **Create repository**。

## 二、推送

在终端执行：

```bash
cd PadPDF-github

git remote add origin https://github.com/llfne/PadPDF.git
git push -u origin main
```

如果之前配过 SSH，也可以把地址换成
`git@github.com:llfne/PadPDF.git`。

推送时可能要求认证。HTTPS 方式需要 Personal Access Token（GitHub 已不支持密码）：

1. 打开 https://github.com/settings/tokens
2. **Generate new token (classic)**
3. 勾选 `repo` 权限，生成后复制
4. 推送时用户名填 `llfne`，密码粘贴 token

## 三、发布版本

DMG 不在仓库里（已由 .gitignore 排除），发布需要手动上传附件。
注意：仓库当前**没有** CI workflow（token 缺 workflow 权限，已移除），
构建全部在本地完成。

```bash
cd PadPDF-github
bash scripts/build.sh          # 版本号取自 Resources/Info.plist，不再写死在脚本里
```

然后到 https://github.com/llfne/PadPDF/releases/new

- Tag：`v1.1`
- Title：`PadPDF 1.1`
- 把 `dist/PadPDF-1.1.dmg` 拖进附件区
- Publish release

也可以命令行打 tag 并推送：

```bash
git tag v1.1 && git push origin v1.1
```

## 四、推送后可能需要调整的地方

1. **README 里的截图**：引用的是 `docs/screenshot.png`，已包含在仓库里，正常显示。
2. **Gatekeeper 提示**：DMG 是 ad-hoc 签名，别人下载后首次打开会看到
   "无法验证开发者"。README 的 Install 部分已说明解决办法（右键打开或
   `xattr -d com.apple.quarantine`）。要彻底消除需要 Apple 开发者账号
   （$99/年）做 notarization。
3. **bundle id**：`com.llfne.padpdf`，如果以后想改，同时改
   `Resources/Info.plist` 即可。

## 五、检查清单

- [x] 源码与资源文件已提交，工作区干净
- [x] 占位符（`<you>`、`<your name>`）已全部替换为 `llfne`
- [x] bundle id 为 `com.llfne.padpdf`
- [x] `scripts/build.sh` 权限为 755，可直接执行
- [x] `build/`、`dist/`、`*.dmg` 已由 .gitignore 排除
- [x] 无调试代码残留
- [x] 已推送到 main（v1.0.0、v1.1 均已发布）

## 六、1.1 发布记录

- tag：`v1.1`（commit `5617b67`）
- Release：https://github.com/llfne/PadPDF/releases/tag/v1.1
- 附件：`PadPDF-1.1.dmg`（1,142,266 字节）
- 注意：DMG 必须在**正常终端**里生成。受限沙箱里 `hdiutil` 无法创建 APFS 镜像，
  报错是误导性的「目录非空」；`scripts/build.sh` 已把这个原因打印出来。
- 附件二：`PadPDF-1.1-unsigned.ipa`（231,696 字节），由 `scripts/build-ipa.sh` 生成。
  未签名，需用户自行注入证书；不含 `embedded.mobileprovision`。
