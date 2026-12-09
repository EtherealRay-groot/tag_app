"""把 assets/icon/app_icon_1024.png 分发成 iOS 与 Android 需要的全部图标尺寸。

先跑 build_app_icon.py 生成 1024 母图，再跑本脚本。
iOS 与 Android 都从同一张母图缩放，保证两端视觉一致。
"""

from pathlib import Path

from PIL import Image

ROOT = Path(r"D:\Flutter\tag_app")
MASTER = ROOT / "assets" / "icon" / "app_icon_1024.png"
IOS_DIR = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"

# iOS: (文件名, 像素)
IOS_SIZES = [
    ("Icon-App-20x20@1x.png", 20),
    ("Icon-App-20x20@2x.png", 40),
    ("Icon-App-20x20@3x.png", 60),
    ("Icon-App-29x29@1x.png", 29),
    ("Icon-App-29x29@2x.png", 58),
    ("Icon-App-29x29@3x.png", 87),
    ("Icon-App-40x40@1x.png", 40),
    ("Icon-App-40x40@2x.png", 80),
    ("Icon-App-40x40@3x.png", 120),
    ("Icon-App-60x60@2x.png", 120),
    ("Icon-App-60x60@3x.png", 180),
    ("Icon-App-76x76@1x.png", 76),
    ("Icon-App-76x76@2x.png", 152),
    ("Icon-App-83.5x83.5@2x.png", 167),
    ("Icon-App-1024x1024@1x.png", 1024),
]

# Android: (密度目录, 边长)
ANDROID_SIZES = [
    ("mipmap-mdpi", 48),
    ("mipmap-hdpi", 72),
    ("mipmap-xhdpi", 96),
    ("mipmap-xxhdpi", 144),
    ("mipmap-xxxhdpi", 192),
]


def main() -> None:
    master = Image.open(MASTER).convert("RGB")
    if master.size != (1024, 1024):
        raise SystemExit(f"母图必须是 1024x1024，实际 {master.size}")

    for name, px in IOS_SIZES:
        out = IOS_DIR / name
        # iOS 图标不允许带 alpha，转 RGB 再存
        master.resize((px, px), Image.LANCZOS).convert("RGB").save(out, "PNG")
        print(f"iOS   {name:32s} {px}x{px}")

    for folder, px in ANDROID_SIZES:
        out = ANDROID_RES / folder / "ic_launcher.png"
        if out.parent.exists():
            master.resize((px, px), Image.LANCZOS).convert("RGB").save(out, "PNG")
            print(f"Android {folder:16s} {px}x{px}")

    print("done")


if __name__ == "__main__":
    main()
