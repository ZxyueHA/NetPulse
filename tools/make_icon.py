#!/usr/bin/env python3
"""生成 NetPulse 的 AppIcon.icns（蓝→青渐变圆角方 + 白色脉搏线）。

按 Apple 的图标网格：1024×1024 画布，内容区 824×824、圆角 185，带柔和投影，
这样在启动台 / 访达里和系统 App 图标的大小观感一致。

用法：python3 tools/make_icon.py      （依赖 Pillow）
"""
import os
import shutil
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFilter

CANVAS = 1024
CONTENT = 824
PAD = (CANVAS - CONTENT) // 2   # 100
RADIUS = 185
C1 = (47, 107, 255)   # #2F6BFF
C2 = (18, 194, 160)   # #12C2A0
LINE_WIDTH = 46
SHADOW_BLUR = 30
SHADOW_ALPHA = 36

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_ICNS = os.path.join(ROOT, "Resources", "AppIcon.icns")


def gradient(size: int) -> Image.Image:
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            t = t * t * (3 - 2 * t)  # smoothstep，过渡更柔和
            px[x, y] = tuple(int(C1[i] + (C2[i] - C1[i]) * t) for i in range(3))
    return img


def draw_content() -> Image.Image:
    """824×824 的圆角方，不含投影。"""
    art = gradient(CONTENT).convert("RGBA")

    # 底部一点点暗角，避免整块过于平
    shade = Image.new("L", (CONTENT, CONTENT), 0)
    d = ImageDraw.Draw(shade)
    for i in range(120):
        alpha = int(16 * (1 - i / 120))
        d.rounded_rectangle(
            [i, i, CONTENT - i, CONTENT - i],
            radius=max(1, RADIUS - i),
            outline=alpha,
            width=1,
        )
    dark = Image.new("RGBA", (CONTENT, CONTENT), (0, 20, 60, 0))
    dark.putalpha(shade)
    art = Image.alpha_composite(art, dark)

    # 左上柔光
    glow = Image.new("L", (CONTENT, CONTENT), 0)
    ImageDraw.Draw(glow).ellipse(
        [-CONTENT * 0.35, -CONTENT * 0.55, CONTENT * 0.75, CONTENT * 0.45], fill=52
    )
    glow = glow.filter(ImageFilter.GaussianBlur(72))
    white = Image.new("RGBA", (CONTENT, CONTENT), (255, 255, 255, 0))
    white.putalpha(glow)
    art = Image.alpha_composite(art, white)

    # 圆角遮罩
    mask = Image.new("L", (CONTENT, CONTENT), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, CONTENT - 1, CONTENT - 1], radius=RADIUS, fill=255
    )
    content = Image.new("RGBA", (CONTENT, CONTENT), (0, 0, 0, 0))
    content.paste(art, (0, 0), mask)

    # 脉搏线
    points = [
        (0.17, 0.500),
        (0.356, 0.500),
        (0.406, 0.578),
        (0.462, 0.238),
        (0.536, 0.748),
        (0.592, 0.436),
        (0.648, 0.500),
        (0.830, 0.500),
    ]
    pts = [(x * CONTENT, y * CONTENT) for x, y in points]
    draw = ImageDraw.Draw(content)
    draw.line(pts, fill=(255, 255, 255, 255), width=LINE_WIDTH, joint="curve")
    r = LINE_WIDTH / 2
    for x, y in (pts[0], pts[-1]):
        draw.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 255))
    return content


def build_master() -> Image.Image:
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    content = draw_content()

    # 投影：把内容轮廓压暗、模糊后往下挪一点
    silhouette = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    shadow_mask = Image.new("L", (CANVAS, CANVAS), 0)
    ImageDraw.Draw(shadow_mask).rounded_rectangle(
        [PAD, PAD + 10, PAD + CONTENT, PAD + CONTENT + 10], radius=RADIUS, fill=SHADOW_ALPHA
    )
    shadow_mask = shadow_mask.filter(ImageFilter.GaussianBlur(SHADOW_BLUR))
    black = Image.new("RGBA", (CANVAS, CANVAS), (10, 20, 40, 0))
    black.putalpha(shadow_mask)
    silhouette = Image.alpha_composite(silhouette, black)
    canvas = Image.alpha_composite(canvas, silhouette)

    canvas.paste(content, (PAD, PAD), content)
    return canvas


def export_iconset(master: Image.Image, iconset: str) -> None:
    specs = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024),
    ]
    for name, size in specs:
        master.resize((size, size), Image.LANCZOS).save(os.path.join(iconset, name))


def main() -> None:
    master = build_master()
    tmp = tempfile.mkdtemp()
    try:
        iconset = os.path.join(tmp, "AppIcon.iconset")
        os.makedirs(iconset)
        export_iconset(master, iconset)
        subprocess.run(
            ["iconutil", "-c", "icns", iconset, "-o", OUT_ICNS],
            check=True,
        )
        master.save(os.path.join(ROOT, "Resources", "AppIcon-1024.png"))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print(f"已生成 {OUT_ICNS}")


if __name__ == "__main__":
    main()
