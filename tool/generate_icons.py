#!/usr/bin/env python3
"""
Deterministically generate launcher icons, adaptive layers, notification icon
and Play Store graphics.

Code-generated rather than sourced or AI-made: reproducible byte-for-byte, no
third-party licence, one-line rebrand. CI regenerates and fails on drift.

Design: a 2x2 kakuro fragment - one dark split-diagonal clue cell showing
"16\\" over two entry cells holding 7 and 9. It says "kakuro" instantly to
anyone who knows the puzzle, and reads as a clean numeric mark to anyone who
does not.
"""
from PIL import Image, ImageDraw, ImageFont
import os

ROOT  = os.path.join(os.path.dirname(__file__), '..')
RES   = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
BRAND = os.path.join(ROOT, 'assets', 'branding')

VIOLET_DEEP = (59, 12, 107)
VIOLET      = (106, 62, 156)
BLOCK       = (60, 60, 70)
CREAM       = (248, 246, 250)
INK         = (24, 20, 30)
AMBER       = (180, 83, 10)


def _font(px):
    for p in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
              "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]:
        if os.path.exists(p):
            return ImageFont.truetype(p, px)
    return ImageFont.load_default()


def draw_icon(size, pad_ratio=0.15, bg=CREAM, rounded=True, transparent=False):
    S = 4
    W = size * S
    img = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if not transparent:
        if rounded:
            d.rounded_rectangle([0, 0, W-1, W-1], radius=int(W*0.22), fill=bg)
        else:
            d.rectangle([0, 0, W-1, W-1], fill=bg)

    pad = int(W * pad_ratio)
    cell = (W - 2*pad) / 2.0
    r = int(cell * 0.10)

    # top-left: clue block with diagonal and a "16" across-total
    box = [pad, pad, pad+cell, pad+cell]
    d.rounded_rectangle(box, radius=r, fill=BLOCK)
    d.line([box[0]+cell*0.06, box[1]+cell*0.06,
            box[2]-cell*0.06, box[3]-cell*0.06],
           fill=CREAM, width=max(2, int(cell*0.045)))
    f_clue = _font(int(cell * 0.36))
    txt = "16"
    bb = d.textbbox((0, 0), txt, font=f_clue)
    d.text((box[0]+cell*0.62-(bb[2]-bb[0])/2-bb[0],
            box[1]+cell*0.28-(bb[3]-bb[1])/2-bb[1]),
           txt, font=f_clue, fill=CREAM)

    # top-right and bottom-left: entry cells with 7 and 9
    f_num = _font(int(cell * 0.60))
    for (cx, cy, ch, filled) in [
        (pad+cell, pad,      '7', True),
        (pad,      pad+cell, '9', True),
    ]:
        bx = [cx, cy, cx+cell, cy+cell]
        if filled:
            d.rounded_rectangle(bx, radius=r, fill=VIOLET)
            fg = CREAM
        else:
            d.rounded_rectangle(bx, radius=r, outline=VIOLET_DEEP,
                                width=max(2, int(cell*0.05)))
            fg = INK
        bb = d.textbbox((0, 0), ch, font=f_num)
        d.text((cx+cell/2-(bb[2]-bb[0])/2-bb[0],
                cy+cell/2-(bb[3]-bb[1])/2-bb[1]), ch, font=f_num, fill=fg)

    # bottom-right: empty entry cell, outlined
    bx = [pad+cell, pad+cell, pad+2*cell, pad+2*cell]
    d.rounded_rectangle(bx, radius=r, outline=VIOLET_DEEP,
                        width=max(2, int(cell*0.05)))

    return img.resize((size, size), Image.LANCZOS)


def launcher():
    for folder, px in [('mipmap-mdpi',48), ('mipmap-hdpi',72),
                       ('mipmap-xhdpi',96), ('mipmap-xxhdpi',144),
                       ('mipmap-xxxhdpi',192)]:
        p = os.path.join(RES, folder); os.makedirs(p, exist_ok=True)
        draw_icon(px).save(os.path.join(p, 'ic_launcher.png'))

    # Adaptive foreground must sit in the 66/108 safe zone or it gets clipped.
    for folder, px in [('mipmap-mdpi',108), ('mipmap-hdpi',162),
                       ('mipmap-xhdpi',216), ('mipmap-xxhdpi',324),
                       ('mipmap-xxxhdpi',432)]:
        canvas = Image.new('RGBA', (px, px), (0,0,0,0))
        inner = int(px * 0.60)
        art = draw_icon(inner, pad_ratio=0.02, rounded=False, transparent=True)
        off = (px - inner)//2
        canvas.paste(art, (off, off), art)
        p = os.path.join(RES, folder); os.makedirs(p, exist_ok=True)
        canvas.save(os.path.join(p, 'ic_launcher_foreground.png'))


def notification():
    """Monochrome, transparent: Android tints it and discards colour."""
    for folder, px in [('drawable-mdpi',24), ('drawable-hdpi',36),
                       ('drawable-xhdpi',48), ('drawable-xxhdpi',72),
                       ('drawable-xxxhdpi',96)]:
        S = 8; W = px*S
        img = Image.new('RGBA', (W, W), (0,0,0,0))
        d = ImageDraw.Draw(img)
        cell = W/2.0
        pad = W*0.04
        # filled square top-left, diagonal, two outlined squares
        d.rounded_rectangle([pad, pad, cell-pad, cell-pad],
                            radius=int(cell*0.12), fill=(255,255,255,255))
        for (cx, cy) in [(cell, 0), (0, cell), (cell, cell)]:
            d.rounded_rectangle([cx+pad, cy+pad, cx+cell-pad, cy+cell-pad],
                                radius=int(cell*0.12),
                                outline=(255,255,255,255),
                                width=max(2, int(cell*0.10)))
        p = os.path.join(RES, folder); os.makedirs(p, exist_ok=True)
        img.resize((px,px), Image.LANCZOS).save(
            os.path.join(p,'ic_notification.png'))


def store():
    os.makedirs(BRAND, exist_ok=True)
    draw_icon(512).save(os.path.join(BRAND, 'play_icon_512.png'))

    W, H = 1024, 500
    img = Image.new('RGB', (W, H), CREAM)
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y/H
        d.line([(0,y),(W,y)], fill=(int(248-10*t), int(246-12*t), int(250-8*t)))
    art = draw_icon(350)
    img.paste(art, (72, (H-350)//2), art)
    ft, fs = _font(74), _font(33)
    d.text((470, 148), "Large Print", font=ft, fill=VIOLET_DEEP)
    d.text((470, 228), "Kakuro",      font=ft, fill=VIOLET_DEEP)
    d.text((474, 326), "Big numbers  ·  No timer  ·  Offline",
           font=fs, fill=(72, 66, 84))
    d.rounded_rectangle([474, 378, 690, 390], radius=6, fill=AMBER)
    img.save(os.path.join(BRAND, 'play_feature_1024x500.png'))


if __name__ == '__main__':
    launcher(); notification(); store()
    print('icons + store graphics generated')
