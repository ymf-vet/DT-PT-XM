#!/usr/bin/env python3
# 生成「喻式法」应用图标（矢量风格，PIL 绘制）：
#   品牌绿 #2E7D6B 圆角方 + 白色爪印（动物形象）+ 肉垫里品牌色行书「喻」字
#   + 下方红/黄/绿三点（三点 = 吃/药/训 三模块，也对应判定四色里的红·黄·绿）。
# 字体：华文行楷 STXINGKA.TTF（Windows 自带）；找不到时回退微软雅黑，再不行就跳过字。
# 产出覆盖：Web icons/favicon、Android mipmap 五档、iOS AppIcon 全套。
# 用法：python tools/make_icons.py   （在仓库根目录跑）
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.path.join(ROOT, 'app')
BRAND = (0x2E, 0x7D, 0x6B, 255)
WHITE = (255, 255, 255, 255)
DOTS = [(0xD3, 0x2F, 0x2F, 255), (0xF2, 0xB7, 0x05, 255), (0x66, 0xBB, 0x6A, 255)]  # 红 黄 绿
TOES = [(286, 420, 76), (430, 300, 80), (594, 300, 80), (738, 420, 76)]
S = 1024  # 绘制画布（超采样，最后缩到目标尺寸）
FONT_CANDIDATES = ['C:/Windows/Fonts/STXINGKA.TTF', 'C:/Windows/Fonts/STXINGKA.TTC',
                   'C:/Windows/Fonts/msyhbd.ttc', 'C:/Windows/Fonts/simhei.ttf']


def _content_layer():
    """爪印 + 三色点，透明底 RGBA 层（1024）。"""
    # 肉垫：四个圆做平滑并集（模糊 → 阈值），得到自然的三瓣形
    m = Image.new('L', (S, S), 0)
    dm = ImageDraw.Draw(m)
    dm.ellipse([512 - 170, 560 - 160, 512 + 170, 560 + 160], fill=255)
    dm.ellipse([512 - 225, 640 - 128, 512 - 15, 640 + 128], fill=255)
    dm.ellipse([512 + 15, 640 - 128, 512 + 225, 640 + 128], fill=255)
    dm.ellipse([512 - 140, 672 - 128, 512 + 140, 672 + 128], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(14)).point(lambda v: 255 if v >= 128 else 0)

    layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    layer.paste(Image.new('RGBA', (S, S), WHITE), (0, 0), m)
    d = ImageDraw.Draw(layer)
    for (x, y, r) in TOES:
        d.ellipse([x - r, y - r, x + r, y + r], fill=WHITE)
    # 肉垫里：品牌色行书「喻」字（找不到字体就跳过，不影响图标）
    fp = next((p for p in FONT_CANDIDATES if os.path.exists(p)), None)
    if fp is not None:
        f = ImageFont.truetype(fp, 300)
        bb = d.textbbox((0, 0), '喻', font=f)
        tw, th = bb[2] - bb[0], bb[3] - bb[1]
        d.text((512 - tw / 2 - bb[0], 640 - th / 2 - bb[1]), '喻', font=f, fill=BRAND)
    for i, c in enumerate(DOTS):
        x = 512 + (i - 1) * 110
        y = 880
        d.ellipse([x - 34, y - 34, x + 34, y + 34], fill=c)
    return layer


_LAYER = None


def draw_icon(size, maskable=False):
    """maskable=True：背景铺满整格，内容缩进安全区（中心 ~76%）。"""
    global _LAYER
    if _LAYER is None:
        _LAYER = _content_layer()
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if maskable:
        d.rectangle([0, 0, S - 1, S - 1], fill=BRAND)
        k = 0.76
        w = int(S * k)
        small = _LAYER.resize((w, w), Image.LANCZOS)
        img.alpha_composite(small, ((S - w) // 2, (S - w) // 2))
    else:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.22), fill=BRAND)
        img.alpha_composite(_LAYER)
    return img.resize((size, size), Image.LANCZOS)


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def main():
    # Web
    save(draw_icon(192), os.path.join(APP, 'web/icons/Icon-192.png'))
    save(draw_icon(512), os.path.join(APP, 'web/icons/Icon-512.png'))
    save(draw_icon(192, maskable=True), os.path.join(APP, 'web/icons/Icon-maskable-192.png'))
    save(draw_icon(512, maskable=True), os.path.join(APP, 'web/icons/Icon-maskable-512.png'))
    save(draw_icon(64), os.path.join(APP, 'web/favicon.png'))
    # Android mipmap
    for dpi, px in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        save(draw_icon(px), os.path.join(APP, f'android/app/src/main/res/mipmap-{dpi}/ic_launcher.png'))
    # iOS AppIcon 全套（按文件名解析尺寸，支持 83.5 这类小数）
    ios_dir = os.path.join(APP, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
    for name in os.listdir(ios_dir):
        if not name.endswith('.png'):
            continue
        base = name[len('Icon-App-'):].rsplit('.', 1)[0]
        wh, scale = base.split('@')
        w = float(wh.split('x')[0])
        sc = int(scale.replace('x', ''))
        px = int(round(w * sc))
        save(draw_icon(px), os.path.join(ios_dir, name))
    print('icons done')


if __name__ == '__main__':
    main()
