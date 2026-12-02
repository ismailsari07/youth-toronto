"""Android app icons and splash images from the App Store artwork (option A, chosen
2026-12-02: the artwork fills the 72 dp a launcher shows, as on iOS; round masks trim
the leaf's tips, the crescent and star stay inside the 66 dp safe circle).

Writes:
- mipmap-*/ic_launcher_foreground.png  108 dp adaptive foreground (the artwork, its
  edges carried into the 18 dp margin a launcher may reveal while animating)
- mipmap-*/ic_launcher_monochrome.png  108 dp themed-icon layer (Android 13+): the
  leaf in white, the crescent and star cut out; the system tints it
- mipmap-*/ic_launcher.png             48 dp legacy icon (Android 7), rounded square
- drawable-*/splash_tile.png           96 dp launch tile (Android 7-11), the iOS
  LaunchImage's rounded tile
- android/play/icon-512.png            Google Play listing icon (Play adds its mask)

Run from the repo root: python3 tool/gen_android_icons.py
"""
import os
from PIL import Image, ImageChops, ImageDraw

SRC = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
TILE = 'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png'
RES = 'android/app/src/main/res'
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

art = Image.open(SRC).convert('RGB')


def leaf_alpha(img):
    """The red leaf as alpha; the white crescent and star (and the off-white
    ground) stay transparent."""
    r, g, _ = img.split()
    diff = ImageChops.subtract(r, g)
    return diff.point(lambda v: 255 if v > 120 else (0 if v < 40 else (v - 40) * 255 // 80))


def bleed(img, size, inner):
    """[img] scaled to [inner] px, centred on a [size] px canvas whose margin
    repeats the artwork's edge pixels (no seam if the launcher shows it)."""
    a = img.resize((inner, inner), Image.LANCZOS)
    m = (size - inner) // 2
    out = Image.new(img.mode, (size, size))
    out.paste(a.resize((size, size), Image.NEAREST).resize((size, size)), (0, 0))  # base
    # Edges stretched outwards, then the artwork itself on top.
    out.paste(a.crop((0, 0, inner, 1)).resize((inner, m)), (m, 0))
    out.paste(a.crop((0, inner - 1, inner, inner)).resize((inner, m)), (m, m + inner))
    out.paste(a.crop((0, 0, 1, inner)).resize((m, inner)), (0, m))
    out.paste(a.crop((inner - 1, 0, inner, inner)).resize((m, inner)), (m + inner, m))
    for (x, y, cx, cy) in [(0, 0, 0, 0), (m + inner, 0, inner - 1, 0),
                           (0, m + inner, 0, inner - 1), (m + inner, m + inner, inner - 1, inner - 1)]:
        out.paste(Image.new(img.mode, (m, m), a.getpixel((cx, cy))), (x, y))
    out.paste(a, (m, m))
    return out


def rounded(img, radius_ratio):
    mask = Image.new('L', (img.width * 4, img.height * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, mask.width - 1, mask.height - 1], radius=int(mask.width * radius_ratio), fill=255)
    out = img.convert('RGBA')
    out.putalpha(mask.resize(img.size, Image.LANCZOS))
    return out


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)


for name, scale in DENSITIES.items():
    size, inner = round(108 * scale), round(72 * scale)
    save(bleed(art, size, inner), f'{RES}/mipmap-{name}/ic_launcher_foreground.png')
    alpha = bleed(leaf_alpha(art.resize((1024, 1024))), size, inner)
    mono = Image.new('RGBA', (size, size), (255, 255, 255, 0))
    mono.putalpha(alpha)
    save(mono, f'{RES}/mipmap-{name}/ic_launcher_monochrome.png')
    legacy = round(48 * scale)
    icon = rounded(art.resize((legacy, legacy), Image.LANCZOS), 0.2)
    save(icon, f'{RES}/mipmap-{name}/ic_launcher.png')
    tile = round(96 * scale)
    save(Image.open(TILE).convert('RGBA').resize((tile, tile), Image.LANCZOS),
         f'{RES}/drawable-{name}/splash_tile.png')

save(art.resize((512, 512), Image.LANCZOS), 'android/play/icon-512.png')
print('written')
