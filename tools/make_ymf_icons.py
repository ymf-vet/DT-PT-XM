#!/usr/bin/env python3
# 用喻马分品牌标识（人＋马水墨方章）生成全平台应用图标。
# 源图：app/assets/brand/ymf_logo.png（1024×1024，米色底）。
# 产出：Android mipmap 五档、iOS AppIcon 全套、Web favicon / icons（含 maskable）。
# 用法：在仓库根目录执行 python tools/make_ymf_icons.py
import os
from PIL import Image, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.path.join(ROOT, "app")
SRC = os.path.join(APP, "assets", "brand", "ymf_logo.png")

raw = Image.open(SRC).convert("RGBA")
BG = raw.getpixel((0, 0))  # 源图米色底（243,237,224）

# 去掉源图四周留白：按背景色差求内容边界，让水墨方章铺满整个图标。
flat = Image.new("RGB", raw.size, BG[:3])
diff = ImageChops.difference(raw.convert("RGB"), flat).convert("L")
bbox = diff.point(lambda v: 255 if v > 12 else 0).getbbox()
mark = raw.crop(bbox) if bbox else raw
side = max(mark.size)
source = Image.new("RGBA", (side, side), BG)
source.alpha_composite(mark, ((side - mark.width) // 2, (side - mark.height) // 2))
print(f"logo content bbox: {bbox} -> square {side}x{side}")


def save(path, size, scale=1.0):
    """按目标尺寸缩放；scale<1 时居中留边，用于 maskable 安全区。"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if scale == 1.0:
        img = source.resize((size, size), Image.LANCZOS)
    else:
        inner = int(size * scale)
        img = Image.new("RGBA", (size, size), BG)
        mark = source.resize((inner, inner), Image.LANCZOS)
        img.alpha_composite(mark, ((size - inner) // 2, (size - inner) // 2))
    img.convert("RGB").save(path, "PNG", optimize=True)
    print(f"{os.path.relpath(path, ROOT)}: {size}x{size}")


# Android：ic_launcher（旧系统用位图）+ 自适应图标前景（API 26+ 原生，不再被启动器缩小）
for density, size in [
    ("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
    ("xxhdpi", 144), ("xxxhdpi", 192),
]:
    save(os.path.join(APP, "android", "app", "src", "main", "res",
                      f"mipmap-{density}", "ic_launcher.png"), size)

# 自适应图标前景：透明底，图案占画布 92%，外圈由背景色补齐
for density, size in [
    ("mdpi", 108), ("hdpi", 162), ("xhdpi", 216),
    ("xxhdpi", 324), ("xxxhdpi", 432),
]:
    path = os.path.join(APP, "android", "app", "src", "main", "res",
                        f"mipmap-{density}", "ic_launcher_foreground.png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    inner = int(size * 0.92)
    fg = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    fg.alpha_composite(source.resize((inner, inner), Image.LANCZOS),
                       ((size - inner) // 2, (size - inner) // 2))
    fg.save(path, "PNG", optimize=True)
    print(f"{os.path.relpath(path, ROOT)}: {size}x{size} (foreground)")

anydpi = os.path.join(APP, "android", "app", "src", "main", "res", "mipmap-anydpi-v26")
os.makedirs(anydpi, exist_ok=True)
adaptive = ('<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background"/>\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
            '</adaptive-icon>\n')
for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
    with open(os.path.join(anydpi, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(adaptive)
    print(f"android/.../mipmap-anydpi-v26/{name}")

values = os.path.join(APP, "android", "app", "src", "main", "res", "values")
os.makedirs(values, exist_ok=True)
with open(os.path.join(values, "ic_launcher_background.xml"), "w",
          encoding="utf-8", newline="\n") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
            f'    <color name="ic_launcher_background">#{BG[0]:02X}{BG[1]:02X}{BG[2]:02X}</color>\n'
            '</resources>\n')
print("android/.../values/ic_launcher_background.xml")

# iOS：AppIcon.appiconset（按现有文件名与像素尺寸生成）
ios = os.path.join(APP, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
for name, size in [
    ("Icon-App-20x20@1x.png", 20), ("Icon-App-20x20@2x.png", 40),
    ("Icon-App-20x20@3x.png", 60),
    ("Icon-App-29x29@1x.png", 29), ("Icon-App-29x29@2x.png", 58),
    ("Icon-App-29x29@3x.png", 87),
    ("Icon-App-40x40@1x.png", 40), ("Icon-App-40x40@2x.png", 80),
    ("Icon-App-40x40@3x.png", 120),
    ("Icon-App-60x60@2x.png", 120), ("Icon-App-60x60@3x.png", 180),
    ("Icon-App-76x76@1x.png", 76), ("Icon-App-76x76@2x.png", 152),
    ("Icon-App-83.5x83.5@2x.png", 167),
    ("Icon-App-1024x1024@1x.png", 1024),
]:
    save(os.path.join(ios, name), size)

# Web：favicon + PWA 图标；maskable 留 10% 安全边距
save(os.path.join(APP, "web", "favicon.png"), 64)
for size in (192, 512):
    save(os.path.join(APP, "web", "icons", f"Icon-{size}.png"), size)
    save(os.path.join(APP, "web", "icons", f"Icon-maskable-{size}.png"),
         size, scale=0.90)

print("完成：喻马分品牌图标已生成（Android / iOS / Web）")
