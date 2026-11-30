"""Makes Android's monochrome notification icon (res/drawable-*/ic_stat_notify.png)
from the App Store icon: the white crescent and star on the red leaf, as alpha
only (Android draws the small icon in one colour). Run from the repo root:
python3 tool/gen_android_notification_icon.py
"""
from PIL import Image

SRC = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
# The crescent and star sit in this box of the 1024 px artwork; only these two
# parts of it are read (the leaf's white surroundings touch the box's corner).
BOX = (20, 330, 500, 700)
PARTS = [(25, 340, 350, 690), (330, 430, 495, 595)]  # crescent, star
SIZES = {'mdpi': 24, 'hdpi': 36, 'xhdpi': 48, 'xxhdpi': 72, 'xxxhdpi': 96}

src = Image.open(SRC).convert('RGB').crop(BOX)
w, h = src.size
# White on red: the green and blue channels are high only on the white marks.
alpha = Image.new('L', src.size)
px, ap = src.load(), alpha.load()
for y in range(h):
    for x in range(w):
        if not any(l <= x + BOX[0] < r_ and t <= y + BOX[1] < b_
                   for l, t, r_, b_ in PARTS):
            continue
        r, g, b = px[x, y]
        ap[x, y] = max(0, min(255, (min(g, b) - 60) * 255 // 150))
# Square canvas, marks centred, 2 dp of air at 24 dp (Android's icon grid).
side = int(max(w, h) * 24 / 20)
canvas = Image.new('L', (side, side))
canvas.paste(alpha, ((side - w) // 2, (side - h) // 2))
for name, size in SIZES.items():
    a = canvas.resize((size, size), Image.LANCZOS)
    icon = Image.new('RGBA', (size, size), (255, 255, 255, 0))
    icon.putalpha(a)
    out = f'android/app/src/main/res/drawable-{name}/ic_stat_notify.png'
    import os
    os.makedirs(os.path.dirname(out), exist_ok=True)
    icon.save(out, optimize=True)
    print(out, size)
