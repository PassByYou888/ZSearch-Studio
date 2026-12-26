# -*- coding: utf-8 -*-
"""Generate ZSearch Studio promo images (code-drawn, real UI screenshots only)."""
import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
OUT = os.path.join(REPO, "assets", "branding")
SHOTS = os.path.join(REPO, "docs", "images")
os.makedirs(OUT, exist_ok=True)

ICON = os.path.join(OUT, "zsearch-studio-512.png")
SHOT_MAIN = os.path.join(SHOTS, "zsearch-agent-answer.jpg")
SHOT_DETAIL = os.path.join(SHOTS, "zsearch-agent-detail.jpg")

_WIN = os.environ.get("WINDIR") or os.environ.get("SystemRoot") or os.path.join(os.sep, "Windows")
_FONTS = os.path.join(_WIN, "Fonts")
F_CN_B = os.path.join(_FONTS, "msyhbd.ttc")
F_CN = os.path.join(_FONTS, "msyh.ttc")
F_EN_B = os.path.join(_FONTS, "segoeuib.ttf")
F_EN = os.path.join(_FONTS, "segoeui.ttf")


def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except Exception:
        return ImageFont.truetype(F_CN, size)


def hx(s):
    s = s.lstrip("#")
    return np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def gradient(w, h, c1, c2, diag=True):
    a, b = hx(c1), hx(c2)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = ((xx / (w - 1)) * 0.55 + (yy / (h - 1)) * 0.45) if diag else (yy / (h - 1))
    arr = (a[None, None, :] * (1 - t[..., None]) + b[None, None, :] * t[..., None]).astype(np.uint8)
    return Image.fromarray(arr, "RGB").convert("RGBA")


def add_glow(img, box, color, blur, alpha=255):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).ellipse(box, fill=tuple(color) + (alpha,))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))


def add_dots(img, step=44, alpha=26):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    w, h = img.size
    for y in range(0, h, step):
        for x in range(0, w, step):
            d.ellipse([x, y, x + 2, y + 2], fill=(255, 255, 255, alpha))
    img.alpha_composite(layer)


def rounded_paste(img, src, box, radius=18):
    x, y, w, h = box
    im = Image.open(src).convert("RGB").resize((w, h), Image.LANCZOS).convert("RGBA")
    m = Image.new("L", (w * 3, h * 3), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w * 3 - 1, h * 3 - 1], radius=radius * 3, fill=255)
    im.putalpha(m.resize((w, h), Image.LANCZOS))
    # shadow
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([x + 8, y + 18, x + w + 8, y + h + 18], radius=radius, fill=(0, 0, 0, 150))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(26)))
    img.alpha_composite(im, (x, y))
    # border
    bd = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(bd).rounded_rectangle([x, y, x + w - 1, y + h - 1], radius=radius, outline=(94, 234, 212, 150), width=2)
    img.alpha_composite(bd)


def pill(img, x, y, text, f, fg=(224, 255, 248, 255), bg=(14, 96, 82, 170), outline=(94, 234, 212, 130), padx=16, pady=8):
    d = ImageDraw.Draw(img)
    bb = d.textbbox((0, 0), text, font=f)
    w = bb[2] - bb[0] + padx * 2
    h = bb[3] - bb[1] + pady * 2 + 4
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ld = ImageDraw.Draw(lay)
    ld.rounded_rectangle([x, y, x + w, y + h], radius=h // 2, fill=bg, outline=outline, width=1)
    ld.text((x + padx, y + pady - bb[1] + 2), text, font=f, fill=fg)
    img.alpha_composite(lay)
    return w, h


def brand_row(img, x, y, icon_size, name, ver, f_name, f_ver):
    ic = Image.open(ICON).convert("RGBA").resize((icon_size, icon_size), Image.LANCZOS)
    # icon shadow
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([x + 4, y + 8, x + icon_size + 4, y + icon_size + 8], radius=int(icon_size * 0.22), fill=(0, 0, 0, 120))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(12)))
    img.alpha_composite(ic, (x, y))
    d = ImageDraw.Draw(img)
    tx = x + icon_size + 22
    ty = y + (icon_size - 60) // 2 if icon_size >= 80 else y - 2
    d.text((tx, ty), name, font=f_name, fill=(245, 255, 252, 255))
    # version pill
    bb = d.textbbox((tx, ty), name, font=f_name)
    py = ty + (bb[3] - bb[1]) + 16
    pill(img, tx, py, ver, f_ver, fg=(255, 209, 102, 255), bg=(255, 209, 102, 30), outline=(255, 209, 102, 120), padx=12, pady=5)


def bullet(img, x, y, text, f, dot=(255, 209, 102, 255), fg=(226, 245, 240, 255), gap=22):
    d = ImageDraw.Draw(img)
    d.ellipse([x, y + 12, x + 10, y + 22], fill=dot)
    d.text((x + gap, y), text, font=f, fill=fg)


def footer(img, text, f, y_margin=36):
    d = ImageDraw.Draw(img)
    w, h = img.size
    bb = d.textbbox((0, 0), text, font=f)
    d.text(((w - (bb[2] - bb[0])) // 2, h - y_margin - (bb[3] - bb[1])), text, font=f, fill=(150, 200, 190, 210))


def make_hero():
    W, H = 1600, 900
    img = gradient(W, H, "#051D1B", "#0A4037")
    add_glow(img, [980, -260, 1780, 420], (47, 190, 160), 120, 105)
    add_glow(img, [-260, 560, 420, 1120], (255, 209, 102), 130, 50)
    add_dots(img, 44, 24)

    brand_row(img, 84, 62, 92, "ZSearch Studio", "v1.2 · 开源免费", font(F_EN_B, 44), font(F_CN, 21))

    d = ImageDraw.Draw(img)
    d.text((80, 218), "为自由而搜", font=font(F_CN_B, 104), fill=(248, 255, 252, 255))
    d.text((86, 352), "AI 时代的个人深度搜索台", font=font(F_CN_B, 44), fill=(126, 243, 223, 255))

    fb = font(F_CN, 26)
    bullet(img, 88, 456, "Agent 自主选源、改写检索式并复盘补搜", fb)
    bullet(img, 88, 512, "本地模型 / DeepSeek 双计算源，支持脱敏绕搜", fb)
    bullet(img, 88, 568, "边搜边爬 + 反馈过滤，直出文件 / 磁力 / 文档", fb)

    tw, th = pill(img, 86, 654, "Lazarus + FPC 原生 UI", font(F_CN, 20))
    pill(img, 86 + tw + 12, 654, "14 个自研插件", font(F_CN, 20))
    tw2, _ = pill(img, 86, 712, "11 类结果形态", font(F_CN, 20))
    pill(img, 86 + tw2 + 12, 712, "AI 拆图找图", font(F_CN, 20))

    d.text((88, 824), "zpascal.net  ·  github.com/PassByYou888/ZSearch-Studio  ·  MIT", font=font(F_EN, 19), fill=(160, 210, 200, 220))

    rounded_paste(img, SHOT_MAIN, (806, 176, 716, 474), 18)
    # caption chip above screenshot
    d2 = ImageDraw.Draw(img)
    d2.rounded_rectangle([806, 126, 1040, 164], radius=19, fill=(255, 209, 102, 240))
    d2.text((824, 131), "● Agent 自主搜索实跑", font=font(F_CN_B, 20), fill=(8, 43, 39, 255))
    img.convert("RGB").save(os.path.join(OUT, "zsearch-studio-hero-1600x900.png"))


def make_card():
    W, H = 1200, 630
    img = gradient(W, H, "#051D1B", "#0A4037")
    add_glow(img, [760, -220, 1400, 340], (47, 190, 160), 100, 100)
    add_glow(img, [-160, 400, 360, 800], (255, 209, 102), 100, 45)
    add_dots(img, 40, 22)

    brand_row(img, 52, 40, 64, "ZSearch Studio", "v1.2", font(F_EN_B, 31), font(F_CN, 16))
    d = ImageDraw.Draw(img)
    d.text((48, 142), "为自由而搜", font=font(F_CN_B, 74), fill=(248, 255, 252, 255))
    d.text((52, 236), "AI 时代的个人深度搜索台", font=font(F_CN_B, 28), fill=(126, 243, 223, 255))

    fb = font(F_CN, 21)
    bullet(img, 54, 304, "Agent 自动选源、改写检索式、复盘补搜", fb)
    bullet(img, 54, 348, "本地模型 + 脱敏绕搜 + 边搜边爬", fb)
    bullet(img, 54, 392, "反馈过滤，直出文件 / 磁力 / 文档 / 图片", fb)

    tw, _ = pill(img, 52, 462, "Lazarus + FPC 原生 UI", font(F_CN, 16), padx=13, pady=6)
    pill(img, 52 + tw + 10, 462, "14 个自研插件", font(F_CN, 16), padx=13, pady=6)
    tw2, _ = pill(img, 52, 506, "11 类结果形态", font(F_CN, 16), padx=13, pady=6)
    pill(img, 52 + tw2 + 10, 506, "AI 拆图找图", font(F_CN, 16), padx=13, pady=6)

    d.text((54, 572), "zpascal.net · GitHub 开源 · MIT", font=font(F_CN, 16), fill=(160, 210, 200, 220))

    rounded_paste(img, SHOT_MAIN, (606, 128, 542, 359), 14)
    d2 = ImageDraw.Draw(img)
    d2.rounded_rectangle([606, 88, 800, 118], radius=15, fill=(255, 209, 102, 240))
    d2.text((620, 92), "● Agent 自主搜索实跑", font=font(F_CN_B, 15), fill=(8, 43, 39, 255))
    img.convert("RGB").save(os.path.join(OUT, "zsearch-studio-promo-1200x630.png"))


if __name__ == "__main__":
    make_hero()
    make_card()
    print("promo images written to", OUT)