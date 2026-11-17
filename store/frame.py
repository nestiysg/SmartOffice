"""Turns the raw app screens into App Store screenshots with a caption and Nestiy.

    flutter test test/store_screenshots_test.dart --update-goldens --dart-define=STORE_SHOTS=../store/raw
    python3 store/frame.py

Writes store/appstore/{iphone,iphone-large}/NN-name.png at the sizes App Store Connect asks for
(iPhone with Dynamic Island, medium: 1206 x 2622 (required); large: 1320 x 2868). The app is iPhone only.
Captions never mention plans, prices or buying (the app is the free companion of nestiy.com).
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "store" / "raw"
OUT = ROOT / "store" / "appstore"
# Green, the Nestiy character Smart Office uses (owner's choice, Nov 2026)
POSES = ROOT / "brand" / "green" / "png"
FONT = ROOT / "assets" / "fonts"

# file -> (headline, subline, Nestiy pose)
SHOTS = {
    "01-home": ("Your whole office\nin one place", "Search, what's coming up and your Offices", "hello"),
    "02-office": ("Minutes, notes\nand designs together", "One Office for each team or project", "celebrate"),
    "03-minutes-wizard": ("Meeting minutes,\nstep by step", "Attendees, agenda, decisions and actions", "working"),
    "04-share-minutes": ("Send minutes\nwith one tap", "PDF to everyone, reminders for every owner", "talking"),
    "05-ask-nestiy": ("Ask Nestiy\nfor next steps", "Drafts, checklists and research for any task", "idea"),
    "06-calendar": ("A calendar with\npublic holidays", "Invite guests and add to any calendar", "christmas"),
    "07-note": ("Write, draw\nand highlight", "Pens, colours, shapes, lists and tables", "wink"),
    "08-design": ("Measure rooms\nand layouts", "Lengths, areas and quick calculations", "pointing"),
    "09-dark": ("Light and\ndark themes", "Easy on the eyes, day or night", "sleeping"),
}

DEVICES = {
    # canvas, screen width, top padding, corner radius, headline size, status bar scale
    "iphone": dict(size=(1206, 2622), screen_w=960, pad=100, radius=88, h1=95, h2=46, nestiy=228, status=3),
    "iphone-large": dict(size=(1320, 2868), screen_w=1050, pad=110, radius=96, h1=104, h2=50, nestiy=250, status=3),
}

INK = (33, 33, 33)
CORAL = (46, 125, 50)  # the caption accent: Nestiy green (name kept for creative.py)


def font(weight, size):
    return ImageFont.truetype(str(FONT / f"{weight}.ttf"), size)


def gradient(size):
    w, h = size
    top, mid, bottom = (240, 248, 241), (226, 242, 228), (250, 247, 236)
    img = Image.new("RGB", size)
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        a, b, u = (top, mid, t * 2) if t < 0.5 else (mid, bottom, (t - 0.5) * 2)
        c = tuple(int(a[i] + (b[i] - a[i]) * u) for i in range(3))
        for x in range(w):
            px[x, y] = c
    return img


def status_bar(screen, scale, dark):
    """The iPhone/iPad status bar (time, signal, wifi, battery)."""
    d = ImageDraw.Draw(screen)
    col = (255, 255, 255) if dark else (20, 20, 20)
    s = scale
    w = screen.width
    y = 22 * s if s == 3 else 8 * s
    d.text((52 * s if s == 3 else 24 * s, y), "9:41", font=font("Inter-600", 17 * s), fill=col)
    # battery
    bx = w - (44 * s if s == 3 else 30 * s)
    d.rounded_rectangle((bx, y + 3 * s, bx + 25 * s, y + 15 * s), radius=4 * s, outline=col, width=max(2, s))
    d.rounded_rectangle((bx + 2 * s, y + 5 * s, bx + 23 * s, y + 13 * s), radius=2 * s, fill=col)
    d.rectangle((bx + 26 * s, y + 7 * s, bx + 27 * s, y + 11 * s), fill=col)
    # wifi (three arcs)
    wx, wy = bx - 18 * s, y + 15 * s
    for r in (12, 8, 4):
        d.arc((wx - r * s, wy - r * s, wx + r * s, wy + r * s), 225, 315, fill=col, width=int(2.2 * s))
    d.ellipse((wx - 1.5 * s, wy - 2.5 * s, wx + 1.5 * s, wy + 0.5 * s), fill=col)
    # signal
    sx = wx - 40 * s
    for i in range(4):
        h = (4 + i * 3) * s
        d.rounded_rectangle((sx + i * 5 * s, y + 15 * s - h, sx + i * 5 * s + 3 * s, y + 15 * s), radius=s, fill=col)


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius=radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def frame(device, name):
    cfg = DEVICES[device]
    W, H = cfg["size"]
    headline, sub, pose = SHOTS[name]
    canvas = gradient((W, H)).convert("RGBA")
    d = ImageDraw.Draw(canvas)

    # caption at the top
    margin = (W - cfg["screen_w"]) // 2
    h1 = font("Manrope-ExtraBold", cfg["h1"])
    y = cfg["pad"]
    d.multiline_text((margin, y), headline, font=h1, fill=INK, spacing=int(cfg["h1"] * 0.12))
    box = d.multiline_textbbox((margin, y), headline, font=h1, spacing=int(cfg["h1"] * 0.12))
    sub_y = box[3] + int(cfg["h2"] * 0.5)
    d.text((margin, sub_y), sub, font=font("Manrope-Bold", cfg["h2"]), fill=CORAL)
    sub_bottom = d.textbbox((margin, sub_y), sub, font=font("Manrope-Bold", cfg["h2"]))[3]

    # Nestiy under the caption, sitting on the screen's top edge
    n = cfg["nestiy"]
    pic = Image.open(POSES / f"green-{pose}.png").convert("RGBA")
    pic = pic.crop(pic.getbbox())
    pic.thumbnail((n, n), Image.LANCZOS)
    ny = sub_bottom + int(cfg["h2"] * 0.4)
    sy = ny + int(pic.height * 0.82)

    # the app screen, with a status bar, scaled down with rounded corners and a soft shadow
    screen = Image.open(RAW / device / f"{name}.png").convert("RGB")
    status_bar(screen, cfg["status"], dark=name == "09-dark")
    sw = cfg["screen_w"]
    sh = round(screen.height * sw / screen.width)
    screen = rounded(screen.resize((sw, sh), Image.LANCZOS), cfg["radius"])
    sx = margin
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((sx, sy + 24, sx + sw, sy + sh + 24), radius=cfg["radius"], fill=(20, 60, 30, 60))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(40)))
    border = Image.new("RGBA", (sw + 16, sh + 16), (0, 0, 0, 0))
    ImageDraw.Draw(border).rounded_rectangle((0, 0, sw + 15, sh + 15), radius=cfg["radius"] + 8, fill=(255, 255, 255, 255))
    canvas.alpha_composite(border, (sx - 8, sy - 8))
    canvas.alpha_composite(screen, (sx, sy))
    # Nestiy in the middle, so the status bar's time and icons stay visible
    canvas.alpha_composite(pic, ((W - pic.width) // 2, ny))

    out = OUT / device / f"{name}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out, optimize=True)  # App Store wants no transparency
    return out


if __name__ == "__main__":
    for device in DEVICES:
        for name in SHOTS:
            print(frame(device, name))
