#!/usr/bin/env python3
"""生成 iOS 的 Assets.xcassets（只有 AppIcon，没有第三方素材）。

从 macOS 用的 Resources/AppIcon.icns 抽出 1024x1024 PNG 作为 iOS 图标。
用系统自带的 sips，不依赖任何第三方库。
"""
import json, os, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Resources", "Assets.xcassets")
ICNS = os.path.join(ROOT, "Resources", "AppIcon.icns")
APPICON = os.path.join(ASSETS, "AppIcon.appiconset")


def write_json(path, obj):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=2, ensure_ascii=False)
        f.write("\n")


def main():
    os.makedirs(APPICON, exist_ok=True)
    write_json(os.path.join(ASSETS, "Contents.json"), {"info": {"author": "xcode", "version": 1}})

    ok = False
    with tempfile.TemporaryDirectory() as tmp:
        png = os.path.join(tmp, "icon.png")
        rc = subprocess.run(
            ["sips", "-s", "format", "png", "-Z", "1024", ICNS, "--out", png],
            capture_output=True,
        ).returncode
        if rc == 0 and os.path.exists(png):
            subprocess.run(["cp", png, os.path.join(APPICON, "AppIcon-1024.png")], check=True)
            ok = True
            print("已生成 AppIcon-1024.png")
        else:
            print("警告：无法从 AppIcon.icns 提取图标，请手动放一张 1024x1024 PNG 到 " + APPICON, file=sys.stderr)

    images = []
    if ok:
        images.append({"filename": "AppIcon-1024.png", "idiom": "universal",
                       "platform": "ios", "size": "1024x1024"})
    write_json(os.path.join(APPICON, "Contents.json"), {
        "images": images,
        "info": {"author": "xcode", "version": 1},
    })


if __name__ == "__main__":
    main()
