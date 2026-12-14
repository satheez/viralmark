#!/usr/bin/env python3
"""Draw Viralmark's icons: the app icon and the small keyboard-menu icons.

Writes Resources/AppIcon.png, Resources/AppIcon.icns and Resources/MenuIcon*.tiff.
Only needed after changing the design. Needs Pillow (with raqm for Tamil shaping) and the
Noto Sans Tamil and Inter fonts (OFL), passed as paths:

  python3 scripts/make-icons.py --tamil-font NotoSansTamil.ttf --latin-font Inter.ttf
"""
import argparse
import io
import os
import struct

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "Resources")


def font(path, size, weight=None):
    f = ImageFont.truetype(path, size, layout_engine=ImageFont.Layout.RAQM)
    if weight is not None:
        # Set the weight axis by name, whatever order the font lists its axes in.
        axes = f.get_variation_axes()
        values = [weight if a["name"] in (b"Weight", "Weight") else a["default"] for a in axes]
        f.set_variation_by_axes(values)
    return f


def app_icon(tamil, latin, size=1024):
    scale = 4  # draw big, then shrink, for smooth edges
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))

    # Background squircle with a vertical gradient (deep indigo to teal).
    grad = Image.new("RGBA", (s, s))
    top, bottom = (49, 46, 129), (13, 148, 136)
    gd = ImageDraw.Draw(grad)
    for y in range(s):
        t = y / (s - 1)
        gd.line([(0, y), (s, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)) + (255,))
    mask = Image.new("L", (s, s), 0)
    inset = round(s * 0.09)
    ImageDraw.Draw(mask).rounded_rectangle([inset, inset, s - inset, s - inset], radius=round(s * 0.2), fill=255)
    img.paste(grad, (0, 0), mask)

    d = ImageDraw.Draw(img)
    # A key cap.
    k0, k1 = round(s * 0.24), round(s * 0.76)
    d.rounded_rectangle([k0, k0 + s * 0.03, k1, k1 + s * 0.03], radius=round(s * 0.09), fill=(0, 0, 0, 70))
    d.rounded_rectangle([k0, k0, k1, k1], radius=round(s * 0.09), fill=(248, 250, 252, 255))
    # வி on the key.
    f = font(tamil, round(s * 0.30), 700)
    text = "வி"
    box = d.textbbox((0, 0), text, font=f)
    w, h = box[2] - box[0], box[3] - box[1]
    d.text(((s - w) / 2 - box[0], (s - h) / 2 - box[1] - s * 0.02), text, font=f, fill=(49, 46, 129, 255))
    # A small suggestion bar under it: three dots, the middle one highlighted.
    cy = round(s * 0.66)
    for i, cx in enumerate((0.40, 0.50, 0.60)):
        r = round(s * 0.022)
        x = round(s * cx)
        color = (13, 148, 136, 255) if i == 1 else (148, 163, 184, 255)
        d.ellipse([x - r, cy - r, x + r, cy + r], fill=color)
    return img.resize((size, size), Image.LANCZOS)


def write_icns(png_by_size, path):
    entries = [(b"icp4", 16), (b"icp5", 32), (b"icp6", 64), (b"ic07", 128), (b"ic08", 256),
               (b"ic09", 512), (b"ic10", 1024), (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512)]
    body = b"".join(kind + struct.pack(">I", len(png_by_size[size]) + 8) + png_by_size[size] for kind, size in entries)
    with open(path, "wb") as f:
        f.write(b"icns" + struct.pack(">I", len(body) + 8) + body)


def menu_icon(text, path_font, size_px, weight):
    """A black glyph on transparent, the style macOS uses for keyboard-menu icons."""
    scale = 8
    s = size_px * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    f = font(path_font, round(s * (0.62 if len(text) > 1 else 0.78)), weight)
    box = d.textbbox((0, 0), text, font=f)
    w, h = box[2] - box[0], box[3] - box[1]
    d.text(((s - w) / 2 - box[0], (s - h) / 2 - box[1]), text, font=f, fill=(0, 0, 0, 255))
    return img.resize((size_px, size_px), Image.LANCZOS)


def write_tiff(images, path):
    images[0].save(path, format="TIFF", save_all=True, append_images=images[1:], compression="tiff_lzw")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--tamil-font", required=True)
    p.add_argument("--latin-font", required=True)
    a = p.parse_args()

    big = app_icon(a.tamil_font, a.latin_font)
    big.save(os.path.join(RES, "AppIcon.png"))
    pngs = {}
    for size in (16, 32, 64, 128, 256, 512, 1024):
        buf = io.BytesIO()
        big.resize((size, size), Image.LANCZOS).save(buf, format="PNG")
        pngs[size] = buf.getvalue()
    write_icns(pngs, os.path.join(RES, "AppIcon.icns"))

    write_tiff([menu_icon("En", a.latin_font, 16, 600), menu_icon("En", a.latin_font, 32, 600)],
               os.path.join(RES, "MenuIconEnglish.tiff"))
    write_tiff([menu_icon("த", a.tamil_font, 16, 600), menu_icon("த", a.tamil_font, 32, 600)],
               os.path.join(RES, "MenuIconTamil.tiff"))
    write_tiff([menu_icon("வி", a.tamil_font, 16, 600), menu_icon("வி", a.tamil_font, 32, 600)],
               os.path.join(RES, "MenuIcon.tiff"))
    print("Wrote AppIcon.png, AppIcon.icns and the menu icons")


if __name__ == "__main__":
    main()
