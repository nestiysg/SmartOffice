"""App Store featuring artwork for My Office, no text (like My Wallet's):
store/featuring/header-5244x2950.png and search-results-3840x1646.png, and Google Play's
store/play/feature-graphic-1024x500.png.
A mint-to-sky gradient, the app icon artwork, floating note, calendar and microphone shapes, and
Eggi (the official render, brand/eggi/png/eggi-celebrate.png).

    python3 store/feature_art.py
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
EGGI = ROOT / 'brand' / 'eggi' / 'png' / 'eggi-celebrate.png'
ICON = ROOT / 'assets' / 'icon' / 'source' / 'app_icon_original.jpg'
OUT = ROOT / 'store' / 'featuring'
GREEN = (46, 125, 50)
CYAN = (46, 230, 240)


def gradient(W, H):
    top, mid, bot = (214, 238, 250), (226, 245, 234), (240, 250, 232)
    col = Image.new('RGB', (1, H))
    px = col.load()
    for y in range(H):
        t = y / (H - 1)
        a, b, u = (top, mid, t * 2) if t < .5 else (mid, bot, (t - .5) * 2)
        px[0, y] = tuple(int(a[i] + (b[i] - a[i]) * u) for i in range(3))
    return col.resize((W, H)).convert('RGBA')


def glow_blob(W, H, cx, cy, r, color, alpha):
    a = Image.new('L', (W, H), 0)
    ImageDraw.Draw(a).ellipse((cx - r, cy - r, cx + r, cy + r), fill=alpha)
    layer = Image.new('RGBA', (W, H), color + (0,))
    layer.putalpha(a.filter(ImageFilter.GaussianBlur(r * .45)))
    return layer


def sound_waves(W, H, cx, cy, u):
    """Soft glowing sound-wave arcs, like Nestiy Record listening."""
    a = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(a)
    for i, r in enumerate([.10, .16, .22]):
        rr = u * r
        w = max(4, int(u * .010))
        for start in (-40, 140):
            d.arc((cx - rr, cy - rr, cx + rr, cy + rr), start, start + 80, fill=200 - i * 50, width=w)
    glow = Image.new('RGBA', (W, H), CYAN + (0,))
    glow.putalpha(a.filter(ImageFilter.GaussianBlur(u * .006)))
    sharp = Image.new('RGBA', (W, H), (20, 170, 190, 0))
    sharp.putalpha(a)
    return Image.alpha_composite(glow, sharp)


def shadow_of(im, blur, alpha=70):
    a = im.split()[-1].point(lambda v: v * alpha // 255)
    sh = Image.new('RGBA', im.size, (30, 80, 60, 0))
    sh.putalpha(a)
    pad = blur * 3
    big = Image.new('RGBA', (im.width + pad * 2, im.height + pad * 2), (0, 0, 0, 0))
    big.alpha_composite(sh, (pad, pad))
    return big.filter(ImageFilter.GaussianBlur(blur)), pad


def place(canvas, im, cx, cy, blur):
    sh, pad = shadow_of(im, blur)
    canvas.alpha_composite(sh, (int(cx - im.width / 2 - pad), int(cy - im.height / 2 - pad + blur * .8)))
    canvas.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))


def icon_tile(path):
    """The icon artwork as an iOS-style rounded tile (the source is a soft tile on white)."""
    src = Image.open(path).convert('RGB')
    w, h = src.size
    # the coloured tile sits inside a white margin: find it, then round its corners
    px = src.convert('L').point(lambda v: 255 if v < 246 else 0)
    box = px.getbbox() or (0, 0, w, h)
    out = src.crop(box).convert('RGBA')
    m = Image.new('L', out.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, out.width - 1, out.height - 1), radius=int(out.width * .225), fill=255)
    out.putalpha(m)
    return out


def note_card(s):
    """A sheet of ruled notepaper with a few written lines and a green tick list."""
    w, h = int(s * .78), s
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = int(s * .08)
    d.rounded_rectangle((0, 0, w - 1, h - 1), radius=r, fill=(255, 255, 255, 255), outline=(214, 230, 220, 255), width=max(2, s // 120))
    d.rectangle((0, int(h * .10), w, int(h * .13)), fill=(226, 242, 232, 255))
    lh = h * .095
    for i in range(7):
        y = h * .24 + i * lh
        d.line((w * .10, y, w * .90, y), fill=(206, 226, 214, 255), width=max(2, s // 160))
        if i < 5:
            # a tick box and a written line
            bx = w * .12
            d.rounded_rectangle((bx, y - lh * .62, bx + lh * .42, y - lh * .20), radius=int(lh * .08), outline=GREEN + (255,), width=max(2, s // 140))
            if i < 3:
                d.line((bx + lh * .08, y - lh * .42, bx + lh * .18, y - lh * .30, bx + lh * .36, y - lh * .56), fill=GREEN + (255,), width=max(3, s // 110))
            d.rounded_rectangle((w * .26, y - lh * .50, w * (.80 - .08 * (i % 3)), y - lh * .32), radius=int(lh * .09), fill=(170, 190, 182, 255))
    return im


def calendar_card(s):
    """A tear-off calendar page with a green header and a highlighted day."""
    im = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = int(s * .14)
    d.rounded_rectangle((0, 0, s - 1, s - 1), radius=r, fill=(255, 255, 255, 255), outline=(214, 230, 220, 255), width=max(2, s // 90))
    d.rounded_rectangle((0, 0, s - 1, int(s * .28)), radius=r, fill=GREEN + (255,))
    d.rectangle((0, int(s * .16), s - 1, int(s * .28)), fill=GREEN + (255,))
    for i in (.30, .70):
        d.rounded_rectangle((s * i - s * .04, -s * .04, s * i + s * .04, s * .12), radius=int(s * .03), fill=(30, 90, 40, 255))
    cell = s * .15
    for row in range(3):
        for col in range(5):
            x = s * .12 + col * cell
            y = s * .38 + row * cell
            if (row, col) == (1, 2):
                d.ellipse((x - cell * .05, y - cell * .05, x + cell * .65, y + cell * .65), fill=(236, 111, 176, 255))
            else:
                d.ellipse((x + cell * .15, y + cell * .15, x + cell * .45, y + cell * .45), fill=(196, 214, 204, 255))
    return im


def mic_badge(s):
    """A round green badge with a microphone."""
    im = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((0, 0, s - 1, s - 1), fill=GREEN + (255,))
    d.ellipse((s * .06, s * .06, s * .94, s * .94), outline=(112, 178, 117, 255), width=max(2, s // 40))
    w = s * .18
    d.rounded_rectangle((s / 2 - w / 2, s * .22, s / 2 + w / 2, s * .58), radius=int(w / 2), fill=(255, 255, 255, 255))
    d.arc((s * .30, s * .30, s * .70, s * .66), 0, 180, fill=(255, 255, 255, 255), width=max(3, s // 22))
    d.line((s / 2, s * .66, s / 2, s * .76), fill=(255, 255, 255, 255), width=max(3, s // 22))
    d.line((s * .40, s * .77, s * .60, s * .77), fill=(255, 255, 255, 255), width=max(3, s // 22))
    return im


def render(W, H, name, out=None):
    c = gradient(W, H)
    u = H  # unit: canvas height
    c = Image.alpha_composite(c, glow_blob(W, H, int(W * .55), int(H * .46), int(u * .42), (255, 244, 226), 200))
    c = Image.alpha_composite(c, glow_blob(W, H, int(W * .40), int(H * .52), int(u * .30), (205, 240, 222), 120))
    # the app icon, tilted, left of centre
    icon_s = int(u * .36)
    icon = icon_tile(ICON).resize((icon_s, icon_s), Image.LANCZOS).rotate(-8, resample=Image.BICUBIC, expand=True)
    # positions follow the width, so the wide and the tall canvas both keep everything in view
    place(c, icon, W * .33, H * .50, int(u * .025))
    # a note, a calendar page and the microphone around them
    note = note_card(int(u * .30)).rotate(7, resample=Image.BICUBIC, expand=True)
    place(c, note, W * .14, H * .42, int(u * .018))
    cal = calendar_card(int(u * .20)).rotate(-6, resample=Image.BICUBIC, expand=True)
    place(c, cal, W * .86, H * .32, int(u * .015))
    # Eggi listening, with sound waves, right of centre
    ex, ey = W * .60, H * .50
    c = Image.alpha_composite(c, sound_waves(W, H, int(ex), int(ey), u * 1.4))
    e_s = int(min(u * .58, 1254 * 1.25))
    eggi = Image.open(EGGI).convert('RGBA').resize((e_s, e_s), Image.LANCZOS)
    place(c, eggi, ex, ey, int(u * .02))
    mic = mic_badge(int(u * .14))
    place(c, mic, W * .82, H * .72, int(u * .012))
    dest = out or OUT
    dest.mkdir(parents=True, exist_ok=True)
    c.convert('RGB').save(dest / f'{name}.png', optimize=True)
    print(name, W, H)


render(5244, 2950, 'header-5244x2950')
render(3840, 1646, 'search-results-3840x1646')
render(1024, 500, 'feature-graphic-1024x500', ROOT / 'store' / 'play')  # Google Play
