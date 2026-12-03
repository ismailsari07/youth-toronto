#!/usr/bin/env python3
"""Google Play phone slides from the raw emulator shots of take_android.sh.

    python3 screenshots/compose_android.py --raw screenshots/out-android-raw --fonts <dir> \
        --out screenshots/out-android [--lang en] [--sheet]

Same fonts as compose.py (Inter 4.0). Writes <out>/<lang>/01.png … 10.png: 1080×1920 (9:16), 24-bit
RGB with no alpha, each checked to be under Google Play's 8 MB. With --sheet also <out>/<lang>/sheet.png.

Same design and captions as the App Store set (compose.py): mint gradient (navy on 01 and 10), a
two-line headline and a subtitle near the top, one phone below them cut off by the bottom edge, two
overlapping phones on 07 and 10. Differences: the canvas is 9:16, the phone is a 9:20 Android one (even
bezels, smaller corners, side keys, no notch or island), and slide 03 is the real home-screen widget
captured on the emulator (Android has no lock-screen widgets, so its subtitle says so). Images stay
out of git: screenshots/out-android*/ is ignored.
"""

import argparse
import glob
import os

from PIL import Image, ImageDraw, ImageFilter

import compose as ios  # screenshots/compose.py: captions, fonts and text helpers

W, H = 1080, 1920
RAW_W, RAW_H = 1080, 2400  # take_android.sh's screen: 9:20, a current phone
MAX_BYTES = 8 * 1024 * 1024

LIGHT, DARK = ios.LIGHT, ios.DARK

# One phone at scale 1: an Android slab with a 9:20 screen, cut off by the slide's bottom edge. Frame box and parts, in pixels.
FRAME_W, BEZEL = 760, 18
SCREEN_W = FRAME_W - 2 * BEZEL
SCREEN_H = round(SCREEN_W * RAW_H / RAW_W)
FRAME_H = SCREEN_H + 2 * BEZEL
R_OUTER, R_SCREEN = 80, 64
BODY = (30, 33, 38)       # matte graphite
RIM = (64, 69, 77)        # a 3 px lighter edge, as on a metal frame
KEY = (52, 56, 63)        # side keys
FRAME_X, FRAME_Y = (W - FRAME_W) // 2, 512
TWO_SCALE = 0.68

# Captions: the App Store set's, except slide 3's subtitle (no lock-screen widgets on Android).
CAPTIONS = {lang: dict(slides) for lang, slides in ios.CAPTIONS.items()}
CAPTIONS['en'][3] = (CAPTIONS['en'][3][0], ['Two widget sizes,', 'with the next prayer'])
CAPTIONS['tr'][3] = (CAPTIONS['tr'][3][0], ['İki boy widget,', 'sıradaki namazla birlikte'])
CAPTIONS['fr'][3] = (CAPTIONS['fr'][3][0], ['Deux tailles de widget,', 'avec la prochaine prière'])

# Slide → palette, layout and raw shots. Order and meaning as compose.py's SLIDES.
SLIDES = {
    1: ('dark', 'phone', ['prayer_light']),
    2: ('light', 'phone', ['notifications']),
    3: ('light', 'phone', ['widget']),
    4: ('light', 'phone', ['times']),
    5: ('light', 'phone', ['monthly']),
    6: ('light', 'phone', ['news']),
    7: ('light', 'two', ['community', 'event']),
    8: ('light', 'phone', ['donate']),
    9: ('light', 'phone', ['marriage']),
    10: ('dark', 'two', ['language', 'prayer_dark']),
}


def gradient(top, bottom):
    img = Image.new('RGB', (1, H))
    for y in range(H):
        t = y / (H - 1)
        img.putpixel((0, y), tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img.resize((W, H))


def caption(canvas, fonts, palette, head, sub):
    """compose.py's caption at this canvas's width (1080/1320): headline cap top at 150,
    a line wider than 840 px shrinks the block."""
    k0 = W / 1320
    draw = ImageDraw.Draw(canvas)
    size = 110.0 * k0
    while True:
        font = fonts.get('InterDisplay-Bold', size)
        if max(ios.tracked_width(font, l, -0.0245 * size) for l in head) <= 840 or size < 60:
            break
        size -= 2
    k = size / 110
    cap = font.getbbox('H', anchor='ls')
    base = 150 - cap[1]
    for i, line in enumerate(head):
        ios.draw_tracked(draw, (W / 2, base + i * 113 * k), line, font, palette['head'], -0.0245 * size, 'ms')
    sfont = fonts.get('Inter-Regular', 46 * k0)
    sbase = base + (len(head) - 1) * 113 * k + 99 * k
    for i, line in enumerate(sub):
        ios.draw_tracked(draw, (W / 2, sbase + i * 62 * k0), line, sfont, palette['sub'], -1.0 * k0, 'ms')


def shadow(canvas, box, radius, scale):
    x0, y0, x1, y1 = box
    blur, dy, alpha = 48 * scale, 32 * scale, 0.286
    pad = int(blur * 3)
    layer = Image.new('L', (x1 - x0 + 2 * pad, y1 - y0 + 2 * pad), 0)
    ImageDraw.Draw(layer).rounded_rectangle([pad, pad, pad + x1 - x0, pad + y1 - y0], radius=radius,
                                            fill=round(255 * alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    canvas.paste(Image.new('RGB', layer.size, (0, 0, 0)), (x0 - pad, y0 - pad + round(dy)), layer)


def phone(canvas, raw, x, y, scale=1.0):
    fw, fh = round(FRAME_W * scale), round(FRAME_H * scale)
    r = round(R_OUTER * scale)
    shadow(canvas, (x, y, x + fw, y + fh), r, scale)
    # Side keys on the right edge, Pixel-style: power above, the volume rocker below it.
    d = ImageDraw.Draw(canvas)
    kw = max(2, round(6 * scale))
    for top, length in ((0.20, 0.07), (0.31, 0.13)):
        ky = y + round(fh * top)
        d.rounded_rectangle([x + fw - kw // 2, ky, x + fw + kw, ky + round(fh * length)], radius=kw, fill=KEY)
    rim = max(1, round(3 * scale))
    canvas.paste(Image.new('RGB', (fw, fh), RIM), (x, y), ios.rounded_mask((fw, fh), r))
    canvas.paste(Image.new('RGB', (fw - 2 * rim, fh - 2 * rim), BODY), (x + rim, y + rim),
                 ios.rounded_mask((fw - 2 * rim, fh - 2 * rim), r - rim))
    sw, sh = round(SCREEN_W * scale), round(SCREEN_H * scale)
    sx, sy = x + round(BEZEL * scale), y + round(BEZEL * scale)
    screen = raw.convert('RGB').resize((sw, sh), Image.LANCZOS)
    canvas.paste(screen, (sx, sy), ios.rounded_mask((sw, sh), round(R_SCREEN * scale)))


def load_raw(raw_dir, lang, shot):
    found = sorted(glob.glob(os.path.join(raw_dir, lang, f'*_{shot}.png')))
    if not found:
        raise SystemExit(f'missing raw shot {lang}/{shot} in {raw_dir}')
    img = Image.open(found[0])
    if img.size != (RAW_W, RAW_H):
        raise SystemExit(f'{found[0]} is {img.size}, not {RAW_W}×{RAW_H}')
    return img


def slide(n, lang, raw_dir, fonts):
    mode, layout, shots = SLIDES[n]
    palette = DARK if mode == 'dark' else LIGHT
    canvas = gradient(palette['top'], palette['bottom'])
    head, sub = CAPTIONS[lang][n]
    caption(canvas, fonts, palette, head, sub)
    if layout == 'phone':
        phone(canvas, load_raw(raw_dir, lang, shots[0]), FRAME_X, FRAME_Y)
    else:
        # As compose.py: the first phone behind on the left, the second in front, lower.
        fw = round(FRAME_W * TWO_SCALE)
        phone(canvas, load_raw(raw_dir, lang, shots[0]), 34, 540, TWO_SCALE)
        phone(canvas, load_raw(raw_dir, lang, shots[1]), W - 34 - fw, 690, TWO_SCALE)
    return canvas


def save(img, path):
    img = img.convert('RGB')  # 24-bit, no alpha: Play refuses transparency
    img.save(path, 'PNG', optimize=True)
    size = os.path.getsize(path)
    check = Image.open(path)
    if check.size != (W, H) or check.mode != 'RGB' or size > MAX_BYTES:
        raise SystemExit(f'{path}: {check.size} {check.mode} {size} bytes; Play needs {W}×{H} RGB ≤ 8 MB')


def sheet(paths, out):
    tw, th = 270, 480
    thumbs = [Image.open(p).convert('RGB').resize((tw, th), Image.LANCZOS) for p in paths]
    s = Image.new('RGB', (5 * tw + 6 * 16, 2 * th + 3 * 16), (255, 255, 255))
    for i, t in enumerate(thumbs):
        s.paste(t, (16 + (i % 5) * (tw + 16), 16 + (i // 5) * (th + 16)))
    s.save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--raw', required=True)
    ap.add_argument('--fonts', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--lang', action='append')
    ap.add_argument('--sheet', action='store_true')
    a = ap.parse_args()
    fonts = ios.Fonts(a.fonts)
    for lang in a.lang or ['en', 'tr', 'fr']:
        folder = os.path.join(a.out, lang)
        os.makedirs(folder, exist_ok=True)
        paths = []
        for n in sorted(SLIDES):
            p = os.path.join(folder, f'{n:02d}.png')
            save(slide(n, lang, a.raw, fonts), p)
            paths.append(p)
            print(p, f'{os.path.getsize(p) / 1e6:.1f} MB')
        if a.sheet:
            sheet(paths, os.path.join(folder, 'sheet.png'))


if __name__ == '__main__':
    main()
