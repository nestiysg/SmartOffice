"""Google Play images for My Office, from the same app screens as the App Store ones:

- store/play/phone/NN-name.png   phone screenshots, 1080 x 1920 (9:16; Play allows at most 2:1)
- store/play/feature-graphic-1024x500.png   the feature graphic (no text)
- store/play/app-icon-512.png   the hi-res icon

    flutter test test/store_screenshots_test.dart --update-goldens --dart-define=STORE_SHOTS=../store/raw
    python3 store/play_frame.py
"""
from PIL import Image, ImageDraw, ImageFilter

from frame import CORAL, INK, POSES, RAW, ROOT, SHOTS, font, gradient, rounded

OUT = ROOT / "store" / "play"
W, H = 1080, 1920


def android_status_bar(screen, dark):
    """An Android-style status bar: the time on the left, signal, wifi and battery on the right."""
    s = screen.width / 393  # the raw screens are 393 pt wide
    d = ImageDraw.Draw(screen)
    col = (255, 255, 255) if dark else (30, 30, 30)
    y = 20 * s
    d.text((26 * s, y), "12:30", font=font("Inter-600", int(15 * s)), fill=col)
    # battery (upright)
    bx, by = screen.width - 30 * s, y + 1 * s
    d.rounded_rectangle((bx, by + 2 * s, bx + 9 * s, by + 16 * s), radius=2 * s, fill=col)
    d.rectangle((bx + 3 * s, by, bx + 6 * s, by + 2 * s), fill=col)
    # wifi (a filled fan)
    wx, wy = bx - 14 * s, by + 15 * s
    d.pieslice((wx - 9 * s, wy - 13 * s, wx + 9 * s, wy + 5 * s), 225, 315, fill=col)
    # signal (a filled triangle)
    sx = wx - 30 * s
    d.polygon([(sx, wy), (sx + 15 * s, wy), (sx + 15 * s, wy - 15 * s)], fill=col)


def play_frame(name):
    headline, sub, pose = SHOTS[name]
    canvas = gradient((W, H)).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    h1s, h2s = 74, 38
    margin = 90
    y = 80
    h1 = font("Manrope-ExtraBold", h1s)
    d.multiline_text((margin, y), headline, font=h1, fill=INK, spacing=int(h1s * 0.12))
    box = d.multiline_textbbox((margin, y), headline, font=h1, spacing=int(h1s * 0.12))
    sub_y = box[3] + int(h2s * 0.45)
    d.text((margin, sub_y), sub, font=font("Manrope-Bold", h2s), fill=CORAL)
    sub_bottom = d.textbbox((margin, sub_y), sub, font=font("Manrope-Bold", h2s))[3]

    pic = Image.open(POSES / f"eggi-{pose}.png").convert("RGBA")
    pic = pic.crop(pic.getbbox())
    pic.thumbnail((190, 190), Image.LANCZOS)
    ny = sub_bottom + 14
    sy = ny + int(pic.height * 0.82)

    # the whole screen fits under the caption
    screen = Image.open(RAW / "iphone" / f"{name}.png").convert("RGB")
    android_status_bar(screen, dark=name == "09-dark")
    sh = H - sy - 70
    sw = round(screen.width * sh / screen.height)
    radius = 56
    screen = rounded(screen.resize((sw, sh), Image.LANCZOS), radius)
    sx = (W - sw) // 2
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((sx, sy + 20, sx + sw, sy + sh + 20), radius=radius, fill=(20, 60, 30, 60))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(32)))
    border = Image.new("RGBA", (sw + 14, sh + 14), (0, 0, 0, 0))
    ImageDraw.Draw(border).rounded_rectangle((0, 0, sw + 13, sh + 13), radius=radius + 7, fill=(255, 255, 255, 255))
    canvas.alpha_composite(border, (sx - 7, sy - 7))
    canvas.alpha_composite(screen, (sx, sy))
    canvas.alpha_composite(pic, ((W - pic.width) // 2, ny))

    out = OUT / "phone" / f"{name}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out, optimize=True)
    return out


if __name__ == "__main__":
    # Play shows at most 8 phone screenshots: leave out the dark theme one
    for name in [n for n in SHOTS if n != "09-dark"]:
        print(play_frame(name))
    icon = Image.open(ROOT / "assets" / "icon" / "app_icon.png").convert("RGB").resize((512, 512), Image.LANCZOS)
    icon.save(OUT / "app-icon-512.png", optimize=True)
    print(OUT / "app-icon-512.png")
