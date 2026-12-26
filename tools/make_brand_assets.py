# -*- coding: utf-8 -*-
"""Generate ZSearch Studio brand icons by code (no AI image model).

Outputs to ../assets/branding:
  zsearch-studio.ico            multi-size Windows icon (16..256)
  zsearch-studio-512.png        transparent 512px icon
  zsearch-studio-256.png        transparent 256px icon
  zsearch-studio-icon-sheet.png icon size sheet for docs/promo
"""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
OUT = os.path.join(REPO, "assets", "branding")
os.makedirs(OUT, exist_ok=True)

W = 1024
SS = 3


def hex_rgb(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def gradient_bg(top, bottom, radius=224, size=W):
    c1 = np.array(hex_rgb(top), dtype=np.float32)
    c2 = np.array(hex_rgb(bottom), dtype=np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    t = np.clip((xx * 0.35 + yy * 0.65) / (size - 1), 0, 1)[..., None]
    arr = (c1 * (1 - t) + c2 * t).astype(np.uint8)
    img = Image.fromarray(arr, "RGB").convert("RGBA")
    m = Image.new("L", (size * 4, size * 4), 0)
    md = ImageDraw.Draw(m)
    md.rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=radius * 4, fill=255)
    m = m.resize((size, size), Image.LANCZOS)
    img.putalpha(m)
    return img


def draw_ss():
    layer = Image.new("RGBA", (W * SS, W * SS), (0, 0, 0, 0))
    return layer, ImageDraw.Draw(layer)


def finish(base, layer):
    small = layer.resize((W, W), Image.LANCZOS)
    out = Image.alpha_composite(base, small)
    # keep the squircle silhouette crisp: clip any glow/spill to the background alpha mask
    mask = base.getchannel("A")
    out.putalpha(Image.composite(out.getchannel("A"), Image.new("L", out.size, 0), mask))
    return out


def save_set(icon, prefix):
    icon.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, prefix + "-512.png"))
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, prefix + "-256.png"))
    icon.save(os.path.join(OUT, prefix + ".ico"), format="ICO",
              sizes=[(16, 16), (20, 20), (24, 24), (32, 32), (40, 40), (48, 48), (64, 64), (128, 128), (256, 256)])


def make_zsearch():
    base = gradient_bg("#082B27", "#0E806B", radius=232)
    layer, d = draw_ss()

    def S(v):
        return int(round(v * SS))

    # soft top-left glow
    glow = Image.new("RGBA", (W * SS, W * SS), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([S(-180), S(-220), S(560), S(520)], fill=(94, 234, 212, 55))
    glow = glow.filter(ImageFilter.GaussianBlur(S(60)))
    layer = Image.alpha_composite(layer, glow)
    d = ImageDraw.Draw(layer)

    # inner border
    d.rounded_rectangle([S(26), S(26), S(998), S(998)], radius=S(214), outline=(255, 255, 255, 48), width=S(5))
    d.arc([S(52), S(52), S(972), S(972)], start=195, end=315, fill=(255, 255, 255, 72), width=S(6))

    # lens circle / handle geometry
    cx, cy = 456, 438
    ro, ri = 232, 164
    # shadows
    sh = Image.new("RGBA", (W * SS, W * SS), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh)
    sd.ellipse([S(cx - ro + 12), S(cy - ro + 20), S(cx + ro + 12), S(cy + ro + 20)], fill=(2, 18, 16, 120))
    sd.line([(S(620 + 14), S(610 + 20)), (S(800 + 14), S(790 + 20))], fill=(2, 18, 16, 120), width=S(94))
    sd.ellipse([S(753 + 14), S(743 + 20), S(847 + 14), S(837 + 20)], fill=(2, 18, 16, 120))
    sh = sh.filter(ImageFilter.GaussianBlur(S(14)))
    layer = Image.alpha_composite(layer, sh)
    d = ImageDraw.Draw(layer)

    white = (246, 255, 252, 255)
    # handle with rounded cap
    hx1, hy1, hx2, hy2 = 622, 606, 792, 776
    d.line([(S(hx1), S(hy1)), (S(hx2), S(hy2))], fill=white, width=S(96))
    for hx, hy in [(hx1, hy1), (hx2, hy2)]:
        d.ellipse([S(hx - 48), S(hy - 48), S(hx + 48), S(hy + 48)], fill=white)

    # outer ring and lens
    d.ellipse([S(cx - ro), S(cy - ro), S(cx + ro), S(cy + ro)], fill=white)
    # subtle ring shading lower-right
    d.arc([S(cx - ro), S(cy - ro), S(cx + ro), S(cy + ro)], start=10, end=110, fill=(169, 236, 221, 255), width=S(26))
    d.ellipse([S(cx - ri), S(cy - ri), S(cx + ri), S(cy + ri)], fill=(11, 76, 67, 255))
    # lens inner glow
    d.ellipse([S(cx - ri + 18), S(cy - ri + 18), S(cx + ri - 18), S(cy + ri - 18)], fill=(15, 101, 87, 255))
    d.arc([S(cx - ri + 8), S(cy - ri + 8), S(cx + ri - 8), S(cy + ri - 8)], start=200, end=320, fill=(126, 243, 223, 150), width=S(12))

    def star4(cx0, cy0, ro0, ri0, fill):
        pts = []
        for i in range(8):
            ang = math.radians(-90 + i * 45)
            r = ro0 if i % 2 == 0 else ri0
            pts.append((S(cx0 + r * math.cos(ang)), S(cy0 + r * math.sin(ang))))
        d.polygon(pts, fill=fill)

    star4(cx, cy, 118, 38, (255, 209, 102, 255))
    star4(cx + 128, cy - 108, 54, 17, (126, 243, 223, 255))
    d.ellipse([S(cx - 154), S(cy + 86), S(cx - 126), S(cy + 114)], fill=(94, 234, 212, 255))
    return finish(base, layer)


def make_sheet(icon, path):
    bg = Image.new("RGBA", (920, 300), (14, 19, 26, 255))
    d = ImageDraw.Draw(bg)
    for i, s in enumerate((160, 96, 64, 48, 32, 24, 16)):
        im = icon.resize((s, s), Image.LANCZOS)
        x = 40 + i * 125
        y = 70 + (160 - s) // 2
        bg.alpha_composite(im, (x, y))
        d.text((x + s // 2 - 12, 250), f"{s}px", fill=(154, 168, 184, 255))
    bg.convert("RGB").save(path)


if __name__ == "__main__":
    icon = make_zsearch()
    save_set(icon, "zsearch-studio")
    make_sheet(icon, os.path.join(OUT, "zsearch-studio-icon-sheet.png"))
    print("zsearch branding icons written to", OUT)