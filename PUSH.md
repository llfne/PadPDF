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
cd /Users/l/Documents/deepseek-harness/default-workspace/PadPDF-github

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

## 三、发布第一个版本（可选）

本地已有提交，但 DMG 不在仓库里（已由 .gitignore 排除）。发布方式二选一：

**A. 手动上传**

```bash
cd /Users/l/Documents/deepseek-harness/default-workspace/PadPDF-github
bash scripts/build.sh
```

然后到 https://github.com/llfne/PadPDF/releases/new

- Tag：`v1.0.0`
- Title：`PadPDF 1.0.0`
- 把 `dist/PadPDF-1.0.0.dmg` 拖进附件区
- Publish release

**B. 用 GitHub Actions 自动构建**

仓库里已包含 `.github/workflows/build.yml`，它会：

- 手动触发（Actions 页面点 Run workflow），或
- 打 tag 时自动构建并附加到 Release

打 tag 的写法：

```bash
git tag v1.0.0
git push origin v1.0.0
```

然后在 Actions 跑完后，去 Releases 页面确认 DMG 已附上。

## 四、推送后可能需要调整的地方

1. **README 里的截图**：引用的是 `docs/screenshot.png`，已包含在仓库里，正常显示。
2. **Gatekeeper 提示**：DMG 是 ad-hoc 签名，别人下载后首次打开会看到
   "无法验证开发者"。README 的 Install 部分已说明解决办法（右键打开或
   `xattr -d com.apple.quarantine`）。要彻底消除需要 Apple 开发者账号
   （$99/年）做 notarization。
3. **bundle id**：`com.llfne.padpdf`，如果以后想改，同时改
   `Resources/Info.plist` 即可。

## 五、检查清单

- [x] 38 个文件已提交，工作区干净
- [x] 占位符（`<you>`、`<your name>`）已全部替换为 `llfne`
- [x] bundle id 为 `com.llfne.padpdf`
- [x] `scripts/build.sh` 权限为 755，可直接执行
- [x] `build/`、`dist/`、`*.dmg` 已由 .gitignore 排除
- [x] 无调试代码残留
- [ ] 推送（需要你在终端执行，我无法访问你的 GitHub 凭证）
