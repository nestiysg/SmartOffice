"""The App Store product page artwork (App Store Connect → Product Page Information).

    python3 store/creative.py   (after the screenshots: needs store/raw/iphone/)

Writes store/appstore/creative/header.png (21:9, 3840 x 1646) and
store/appstore/creative/search-results.png (3:2, 3840 x 2560).
Nestiy, the main subject, stays in the middle, where every device shows it.
"""

import math
import random

from PIL import Image, ImageDraw, ImageFilter

from frame import CORAL, INK, OUT, POSES, RAW, font, rounded, status_bar

DEST = OUT / "creative"


def sky(size, top=(196, 225, 250), mid=(226, 224, 250), bottom=(249, 224, 236)):
    """A soft blue-to-pink sky, like the Nestiy turnaround."""
    w, h = size
    col = Image.new("RGB", (1, 256))
    for y in range(256):
        t = y / 255
        a, b, u = (top, mid, t * 2) if t < 0.5 else (mid, bottom, (t - 0.5) * 2)
        col.putpixel((0, y), tuple(int(a[i] + (b[i] - a[i]) * u) for i in range(3)))
    return col.resize((w, h), Image.BICUBIC).convert("RGBA")


def glow(canvas, center, radius, color=(255, 241, 222), alpha=200):
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    x, y = center
    ImageDraw.Draw(layer).ellipse((x - radius, y - radius, x + radius, y + radius), fill=(*color, alpha))
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(radius * 0.45)))


def sparkles(canvas, n, seed, avoid=None):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(canvas)
    w, h = canvas.size
    for _ in range(n):
        x, y = rnd.uniform(0, w), rnd.uniform(0, h)
        if avoid and avoid[0] < x < avoid[2] and avoid[1] < y < avoid[3]:
            continue
        r = rnd.uniform(6, 18)
        c = (255, 255, 255, int(rnd.uniform(140, 230)))
        d.polygon([(x, y - r * 2), (x + r * 0.35, y - r * 0.35), (x + r * 2, y), (x + r * 0.35, y + r * 0.35),
                   (x, y + r * 2), (x - r * 0.35, y + r * 0.35), (x - r * 2, y), (x - r * 0.35, y - r * 0.35)], fill=c)


def phone(name, width, dark=False):
    """An app screen in a white phone frame, with a status bar."""
    screen = Image.open(RAW / "iphone" / f"{name}.png").convert("RGB")
    status_bar(screen, 3, dark=dark)
    h = round(screen.height * width / screen.width)
    r = round(width * 0.09)
    screen = rounded(screen.resize((width, h), Image.LANCZOS), r)
    b = round(width * 0.025)
    out = Image.new("RGBA", (width + 2 * b, h + 2 * b), (0, 0, 0, 0))
    ImageDraw.Draw(out).rounded_rectangle((0, 0, out.width - 1, out.height - 1), radius=r + b, fill=(255, 255, 255, 255))
    out.alpha_composite(screen, (b, b))
    return out


def place(canvas, img, center, angle=0.0, shadow=True):
    """Pastes [img] centred on [center], turned by [angle] degrees, with a soft shadow."""
    if angle:
        img = img.rotate(angle, resample=Image.BICUBIC, expand=True)
    x, y = round(center[0] - img.width / 2), round(center[1] - img.height / 2)
    if shadow:
        a = img.getchannel("A").point(lambda v: v * 0.28)
        sh = Image.new("RGBA", img.size, (60, 50, 110, 0))
        sh.putalpha(a)
        layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        layer.alpha_composite(sh, (max(0, x), max(0, y + 40))) if x >= 0 and y + 40 >= 0 else layer.paste(sh, (x, y + 40), sh)
        canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(45)))
    canvas.paste(img, (x, y), img)


def nestiy(pose, size):
    pic = Image.open(POSES / f"nestiy-{pose}.png").convert("RGBA")
    pic = pic.crop(pic.getbbox())
    scale = size / max(pic.size)
    return pic.resize((round(pic.width * scale), round(pic.height * scale)), Image.LANCZOS)


def header():
    """21:9. The App Store crops the sides on iPhone and puts the app name over the bottom,
    so Nestiy sits in the middle, a little above centre, with the app's screens fanned out
    around it as decoration."""
    W, H = 3840, 1646
    c = sky((W, H))
    sparkles(c, 140, seed=7, avoid=(1500, 150, 2340, 1300))
    # screens: outer pair, then inner pair, all reaching past the bottom edge
    for name, x, y, a, w in [
        ("05-calendar", 420, 1080, 9, 760),
        ("07-design", 3420, 1080, -9, 760),
        ("02-minutes-wizard", 1130, 1010, 4, 800),
        ("04-ask-nestiy", 2710, 1010, -4, 800),
    ]:
        place(c, phone(name, w), (x, y), angle=a)
    glow(c, (W // 2, 700), 620)
    place(c, nestiy("flying", 1080), (W // 2, 700), shadow=False)
    return c.convert("RGB")


def search_results():
    """3:2. Shows the app itself: three screens, a short phrase and Nestiy."""
    W, H = 3840, 2560
    c = sky((W, H))
    sparkles(c, 110, seed=3)
    d = ImageDraw.Draw(c)
    h1 = font("Nunito-900", 200)
    title = "Your office, with Nestiy"
    tw = d.textlength(title, font=h1)
    d.text(((W - tw) / 2, 150), title, font=h1, fill=INK)
    sub = "Minutes, notes, designs and calendar"
    f2 = font("Nunito-800", 110)
    d.text(((W - d.textlength(sub, font=f2)) / 2, 400), sub, font=f2, fill=CORAL)
    for name, x, y, w in [
        ("02-minutes-wizard", 1020, 1880, 900),
        ("05-calendar", 2820, 1880, 900),
        ("01-office", 1920, 1820, 980),
    ]:
        place(c, phone(name, w), (x, y))
    glow(c, (3360, 820), 260, alpha=150)
    place(c, nestiy("hello", 620), (3360, 820), shadow=False)
    return c.convert("RGB")


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    for name, make in [("header", header), ("search-results", search_results)]:
        path = DEST / f"{name}.png"
        make().save(path, optimize=True)
        print(path, Image.open(path).size, Image.open(path).mode)
