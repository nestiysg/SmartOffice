"""Nestiy character generator: writes one SVG per pose (1024 x 1024 canvas, transparent).

The official look is brand/nestiy-turnaround.jpg (front, 3/4, side and back). Every pose is
built from the same parts, so Nestiy stays on-model. Run:  python3 gen.py && node render.js 2048
"""
import math, os

OUT = os.path.join(os.path.dirname(__file__), 'svg')

DEFS = """
<defs>
  <radialGradient id="glow" cx="50%" cy="50%" r="50%">
    <stop offset="0" stop-color="#FFF1DE" stop-opacity="0.85"/>
    <stop offset="0.5" stop-color="#FFE6CC" stop-opacity="0.35"/>
    <stop offset="1" stop-color="#FFE0C2" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="body" cx="0.5" cy="0.42" r="0.62">
    <stop offset="0" stop-color="#FFF4E0"/>
    <stop offset="0.4" stop-color="#FDE3C8"/>
    <stop offset="0.78" stop-color="#F8C9A8"/>
    <stop offset="1" stop-color="#EFB494"/>
  </radialGradient>
  <radialGradient id="shade" cx="0.5" cy="1.0" r="0.7">
    <stop offset="0" stop-color="#E9946F" stop-opacity="0.45"/>
    <stop offset="1" stop-color="#E9946F" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="limb" cx="0.45" cy="0.35" r="0.8">
    <stop offset="0" stop-color="#FCD9BE"/>
    <stop offset="0.75" stop-color="#F2B595"/>
    <stop offset="1" stop-color="#E5A07F"/>
  </radialGradient>
  <radialGradient id="roof" cx="0.42" cy="0.4" r="0.8">
    <stop offset="0" stop-color="#F29E94"/>
    <stop offset="0.55" stop-color="#E9877D"/>
    <stop offset="1" stop-color="#DC756C"/>
  </radialGradient>
  <linearGradient id="brim" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#D96F68"/>
    <stop offset="1" stop-color="#C9615C"/>
  </linearGradient>
  <linearGradient id="pipe" x1="0" y1="0" x2="1" y2="0">
    <stop offset="0" stop-color="#57A6C6"/>
    <stop offset="0.5" stop-color="#3F8DB0"/>
    <stop offset="1" stop-color="#2F7395"/>
  </linearGradient>
  <linearGradient id="wing" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#BFE0F6" stop-opacity="0.78"/>
    <stop offset="0.5" stop-color="#C8BDF2" stop-opacity="0.66"/>
    <stop offset="1" stop-color="#F2C9E4" stop-opacity="0.6"/>
  </linearGradient>
  <filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="3"/></filter>
  <filter id="blur18" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="18"/></filter>
  <filter id="drop" x="-30%" y="-30%" width="160%" height="160%">
    <feDropShadow dx="0" dy="8" stdDeviation="9" flood-color="#8A4A3E" flood-opacity="0.22"/>
  </filter>
</defs>
"""

INK = '#5A3328'
BODY_TOP, BODY_BOT = 404, 862


def body_path(hw=246, cx=512):
    """Egg / bell body: narrower under the roof, roundest in the lower half."""
    t, b = BODY_TOP, BODY_BOT
    return (f'M{cx} {t} C{cx + hw * 0.55} {t} {cx + hw} {t + 96} {cx + hw} {t + 250} '
            f'C{cx + hw} {b - 60} {cx + hw * 0.76} {b} {cx} {b} '
            f'C{cx - hw * 0.76} {b} {cx - hw} {b - 60} {cx - hw} {t + 250} '
            f'C{cx - hw} {t + 96} {cx - hw * 0.55} {t} {cx} {t} Z')


def glow():
    return '<ellipse cx="512" cy="630" rx="420" ry="400" fill="url(#glow)" filter="url(#blur18)"/>'


def leg(x, lift=0):
    y = 828 - lift
    return (f'<path d="M{x - 36} {y} Q{x - 40} {y + 58} {x - 8} {y + 70} Q{x + 22} {y + 74} {x + 32} {y + 48} Q{x + 38} {y + 24} {x + 34} {y} Z" fill="url(#limb)"/>')


def arm(side, angle=18, cx=None, length=56):
    """Small tapered arm nub. angle 0 = hanging straight down, 90 = straight out, 160 = up."""
    if angle > 100:
        length = max(length, 74)  # raised arms read better a little longer
    if side == 'L':
        px = (cx if cx is not None else 512) - 238
        rot = angle
    else:
        px = (cx if cx is not None else 512) + 238
        rot = -angle
    py = 680
    return (f'<g transform="rotate({rot} {px} {py})">'
            f'<path d="M{px - 24} {py - 6} Q{px - 30} {py + length} {px} {py + length + 10} Q{px + 30} {py + length} {px + 24} {py - 6} Z" fill="url(#limb)"/>'
            f'<ellipse cx="{px - 6}" cy="{py + length * 0.45}" rx="7" ry="{length * 0.3}" fill="#FFF1E2" opacity="0.6" filter="url(#soft)"/>'
            f'</g>')


def _wing(cx, cy, rx, ry, rot):
    return (f'<g transform="rotate({rot} {cx} {cy})">'
            f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="url(#wing)" stroke="#A9CBEB" stroke-opacity="0.95" stroke-width="5"/>'
            f'<ellipse cx="{cx - rx * 0.12}" cy="{cy + ry * 0.06}" rx="{rx * 0.7}" ry="{ry * 0.62}" fill="#E6DDFB" fill-opacity="0.25" stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="5"/>'
            f'</g>')


def wing_pair(side, scale=1.0, flap=0, root=None, spread=1.0):
    """Upper + lower butterfly wing on one side, pivoting at the root on the body's back."""
    if root is None:
        root = (706, 560) if side == 'R' else (318, 560)
    rx_, ry_ = root
    sgn = 1 if side == 'R' else -1
    up = _wing(rx_ + sgn * 112 * spread, ry_ - 44, 128, 90, sgn * (-22 - flap))
    lo = _wing(rx_ + sgn * 74 * spread, ry_ + 104, 80, 58, sgn * (30 + flap * 0.6))
    return f'<g transform="translate({rx_} {ry_}) scale({scale}) translate({-rx_} {-ry_})">{up}{lo}</g>'


def chimney(x, y, hole=False, h=110):
    """A blue chimney pipe with a wider cap; hole=True shows the opening (seen from above)."""
    out = (f'<rect x="{x - 32}" y="{y}" width="64" height="{h}" rx="12" fill="url(#pipe)"/>'
           f'<rect x="{x - 46}" y="{y - 20}" width="92" height="44" rx="14" fill="#4C9DBF"/>'
           f'<rect x="{x - 46}" y="{y + 10}" width="92" height="14" rx="7" fill="#3A84A7" opacity="0.7"/>')
    if hole:
        out += f'<ellipse cx="{x}" cy="{y - 12}" rx="34" ry="12" fill="#1F4F68"/>'
    return out


def roof(apex_dx=0, chim=('L', 0), tilt=0):
    """Matte, softly glowing cone with a rounded tip and a thick rounded brim."""
    ax = 512 + apex_dx
    cone = (f'M{ax - 90} 236 Q{ax} 158 {ax + 90} 236 '
            f'Q706 316 770 410 Q800 450 768 472 '
            f'Q512 522 256 472 Q224 450 254 404 '
            f'Q318 316 {ax - 90} 236 Z')
    brim = 'M248 438 Q512 500 776 438 Q800 460 770 478 Q512 534 254 478 Q224 460 248 438 Z'
    side, hole = chim
    cx, cy = {'L': (380, 168), 'R': (644, 168), 'C': (530, 150)}[side]
    pipe = f'<g transform="rotate({-4 if side == "L" else 4 if side == "R" else 0} {cx} 260)">{chimney(cx, cy, hole)}</g>'
    return (f'<g transform="rotate({tilt} 512 450)">{pipe}'
            f'<path d="{cone}" fill="#FFC4B0" opacity="0.45" filter="url(#blur18)"/>'
            f'<path d="{cone}" fill="url(#roof)" filter="url(#drop)"/>'
            f'<path d="{brim}" fill="url(#brim)" opacity="0.92"/></g>')


EYE_Y = 616


def eyes(kind, xs, look=(0, 0), squash=(1, 1)):
    ly = EYE_Y + look[1]
    xs = [x + look[0] for x in xs]
    out = ''
    for i, x in enumerate(xs):
        k = squash[i]
        if kind in ('open', 'wide') or (kind == 'wink' and i == 0):
            rx, ry = (20 if kind != 'wide' else 23) * k, 27 if kind != 'wide' else 31
            out += (f'<ellipse cx="{x}" cy="{ly}" rx="{rx}" ry="{ry}" fill="{INK}"/>'
                    f'<ellipse cx="{x - 6 * k}" cy="{ly - 10}" rx="{6 * k}" ry="6.5" fill="#FFFFFF" opacity="0.85"/>')
        elif kind in ('happy', 'wink'):
            out += f'<path d="M{x - 21 * k} {ly + 6} Q{x} {ly - 20} {x + 21 * k} {ly + 6}" fill="none" stroke="{INK}" stroke-width="10" stroke-linecap="round"/>'
        elif kind == 'closed':
            out += f'<path d="M{x - 21 * k} {ly} Q{x} {ly + 16} {x + 21 * k} {ly}" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
    return out


def mouth(kind, x):
    y = 660
    return {
        'smile': f'<path d="M{x - 26} {y} Q{x} {y + 24} {x + 26} {y}" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>',
        'grin': (f'<path d="M{x - 32} {y - 4} Q{x} {y + 2} {x + 32} {y - 4} Q{x + 28} {y + 38} {x} {y + 40} Q{x - 28} {y + 38} {x - 32} {y - 4} Z" fill="{INK}"/>'
                 f'<path d="M{x - 16} {y + 27} Q{x} {y + 17} {x + 16} {y + 27} Q{x} {y + 38} {x - 16} {y + 27} Z" fill="#E77C6E"/>'),
        'talk': f'<ellipse cx="{x}" cy="{y + 10}" rx="17" ry="15" fill="{INK}"/><ellipse cx="{x}" cy="{y + 18}" rx="10" ry="6" fill="#E77C6E"/>',
        'small': f'<path d="M{x - 13} {y + 6} Q{x} {y + 14} {x + 13} {y + 6}" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>',
        'worry': f'<path d="M{x - 22} {y + 14} Q{x} {y - 2} {x + 22} {y + 14}" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>',
        '': '',
    }[kind]


def brows(kind, xs):
    y = EYE_Y - 44
    l, r = xs
    if kind == 'worry':
        return ''.join(f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="7" stroke-linecap="round" opacity="0.85"/>'
                       for d in (f'M{l - 20} {y + 8} L{l + 18} {y - 4}', f'M{r - 18} {y - 4} L{r + 20} {y + 8}'))
    if kind == 'think':
        return f'<path d="M{r - 22} {y + 2} Q{r} {y - 14} {r + 22} {y - 2}" fill="none" stroke="{INK}" stroke-width="7" stroke-linecap="round" opacity="0.85"/>'
    return ''


def cheeks(xs, sizes=(1, 1)):
    return ''.join(f'<ellipse cx="{x}" cy="664" rx="{34 * k}" ry="22" fill="#E3998A" opacity="0.85" filter="url(#soft)"/>'
                   for x, k in zip(xs, sizes))


def face(p, turn):
    """turn: 0 = front, < 0 = turned toward the viewer's left (3/4)."""
    if turn == 0:
        xs, sq, mx = (440, 584), (1, 1), 512
    else:
        xs, sq, mx = (366, 488), (0.78, 1), 420  # 3/4 left: face moves left, far eye narrower
    out = cheeks((xs[0] - 38, xs[1] + 40), (0.8, 1) if turn else (1, 1))
    out += brows(p.get('brows', ''), xs)
    out += eyes(p.get('eyes', 'open'), xs, p.get('look', (0, 0)), sq)
    out += mouth(p.get('mouth', 'smile'), mx + p.get('look', (0, 0))[0])
    return out


def front_view(p, turn=0):
    flap = p.get('flap', 0)
    parts = [glow()]
    if turn == 0:
        parts += [wing_pair('L', 1.0, flap), wing_pair('R', 1.0, flap)]
    else:  # 3/4 left: the right-hand wings show, the left ones peek out behind
        parts += [wing_pair('L', 0.62, flap, root=(360, 470)), wing_pair('R', 1.05, flap, root=(700, 560))]
    parts += [leg(440), leg(584)]
    hw = 246 if turn == 0 else 240
    bp = body_path(hw)
    parts += [f'<path d="{bp}" fill="url(#body)"/>', f'<path d="{bp}" fill="url(#shade)"/>',
              '<ellipse cx="470" cy="540" rx="110" ry="60" fill="#FFF8EC" opacity="0.45" filter="url(#blur18)"/>']
    la, ra = p.get('arms', (18, 18))
    if la is not None:
        parts.append(arm('L', la, length=p.get('l_len', 56)))
    if ra is not None:
        parts.append(arm('R', ra, length=p.get('r_len', 56)))
    parts.append(face(p, turn))
    parts.append(roof(p.get('apex_dx', -30 if turn else 0), ('L', turn != 0), p.get('roof_tilt', 0)))
    parts += p.get('front', [])
    return ''.join(parts)


def side_view(p):
    """Facing the viewer's left: one eye and cheek on the left edge, wings stacked at the back."""
    parts = [glow(),
             _wing(704, 556, 52, 104, -8), _wing(690, 704, 40, 66, 14),
             leg(500), f'<path d="{body_path(206, 500)}" fill="url(#body)"/>',
             f'<path d="{body_path(206, 500)}" fill="url(#shade)"/>',
             '<ellipse cx="440" cy="540" rx="80" ry="54" fill="#FFF8EC" opacity="0.45" filter="url(#blur18)"/>',
             f'<ellipse cx="318" cy="{EYE_Y}" rx="10" ry="24" fill="{INK}"/>',
             '<ellipse cx="330" cy="664" rx="18" ry="20" fill="#E3998A" opacity="0.85" filter="url(#soft)"/>',
             '<ellipse cx="512" cy="700" rx="32" ry="52" fill="url(#limb)"/>',
             roof(0, ('C', True))]
    return ''.join(parts)


def back_view(p):
    flap = p.get('flap', 0)
    bp = body_path(246)
    parts = [glow(), leg(436), leg(588),
             f'<path d="{bp}" fill="url(#body)"/>', f'<path d="{bp}" fill="url(#shade)"/>',
             wing_pair('L', 1.12, flap, root=(492, 540), spread=1.9), wing_pair('R', 1.12, flap, root=(532, 540), spread=1.9),
             '<circle cx="512" cy="612" r="16" fill="#F2BFA0"/>',
             roof(0, ('R', True))]
    return ''.join(parts)


def svg(p):
    view = p.get('view', 'front')
    char = {'front': lambda: front_view(p), 'three-quarter': lambda: front_view(p, -1),
            'side': lambda: side_view(p), 'back': lambda: back_view(p)}[view]()
    if p.get('transform'):
        char = f'<g transform="{p["transform"]}">{char}</g>'
    if p.get('mirror'):
        char = f'<g transform="translate(1024 0) scale(-1 1)">{char}</g>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            f'{DEFS}{p.get("defs", "")}{"".join(p.get("back", []))}{char}{"".join(p.get("top", []))}</svg>')


# ---------------- props (same soft style as the character) ----------------
CORAL, MINT, AMBER, LAVENDER, CREAM = '#F0896C', '#8ED3B6', '#F6C25F', '#B9A6F0', '#FFF4D6'


def sparkle(x, y, r, color=CREAM, opacity=1.0):
    return (f'<path d="M{x} {y - r} Q{x + r * 0.18} {y - r * 0.18} {x + r} {y} Q{x + r * 0.18} {y + r * 0.18} {x} {y + r} '
            f'Q{x - r * 0.18} {y + r * 0.18} {x - r} {y} Q{x - r * 0.18} {y - r * 0.18} {x} {y - r} Z" fill="{color}" opacity="{opacity}"/>')


def speech_bubble(x, y, w=230, h=150, tail='left'):
    tx = x + 40 if tail == 'left' else x + w - 40
    dots = ''.join(f'<circle cx="{x + w / 2 + (i - 1) * 46}" cy="{y + h / 2}" r="15" fill="{c}"/>' for i, c in enumerate((CORAL, AMBER, MINT)))
    return (f'<g filter="url(#drop)"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="48" fill="#FFFFFF" opacity="0.95"/>'
            f'<path d="M{tx - 22} {y + h - 6} L{tx + (-34 if tail == "left" else 34)} {y + h + 44} L{tx + 22} {y + h - 6} Z" fill="#FFFFFF" opacity="0.95"/></g>{dots}')


def thought_bubble(x, y):
    return (f'<g filter="url(#drop)" opacity="0.96">'
            f'<circle cx="{x}" cy="{y}" r="70" fill="#FFFFFF"/><circle cx="{x + 76}" cy="{y - 18}" r="58" fill="#FFFFFF"/>'
            f'<circle cx="{x + 140}" cy="{y + 10}" r="56" fill="#FFFFFF"/><rect x="{x - 40}" y="{y}" width="200" height="60" rx="30" fill="#FFFFFF"/>'
            f'<circle cx="{x - 50}" cy="{y + 104}" r="22" fill="#FFFFFF"/><circle cx="{x - 84}" cy="{y + 148}" r="12" fill="#FFFFFF"/></g>'
            + ''.join(f'<circle cx="{x + 4 + i * 64}" cy="{y + 18}" r="14" fill="{c}"/>' for i, c in enumerate((LAVENDER, AMBER, MINT))))


def bulb(x, y):
    rays = ''.join(f'<line x1="{x + 92 * math.cos(a)}" y1="{y + 92 * math.sin(a)}" x2="{x + 122 * math.cos(a)}" y2="{y + 122 * math.sin(a)}" '
                   f'stroke="{AMBER}" stroke-width="12" stroke-linecap="round"/>'
                   for a in [math.radians(d) for d in (-150, -115, -65, -30, 0, 180)])
    return (f'<circle cx="{x}" cy="{y}" r="120" fill="#FFE7A0" opacity="0.5" filter="url(#blur18)"/>{rays}'
            f'<circle cx="{x}" cy="{y}" r="66" fill="#FFE07F"/><circle cx="{x - 20}" cy="{y - 22}" r="22" fill="#FFF8DC" opacity="0.9"/>'
            f'<rect x="{x - 32}" y="{y + 52}" width="64" height="44" rx="12" fill="{MINT}"/>'
            f'<rect x="{x - 32}" y="{y + 66}" width="64" height="8" fill="#6FB79A"/>')


def notebook():
    return (f'<g transform="translate(0 56)"><g transform="rotate(-8 560 740)" filter="url(#drop)">'
            f'<rect x="440" y="650" width="230" height="180" rx="22" fill="{MINT}"/>'
            f'<rect x="456" y="662" width="200" height="156" rx="14" fill="#FFFDF5"/>'
            + ''.join(f'<rect x="480" y="{698 + i * 30}" width="{150 - (i % 2) * 40}" height="9" rx="4.5" fill="#D9E7DF"/>' for i in range(4)) +
            f'<rect x="620" y="650" width="22" height="64" rx="4" fill="{CORAL}"/>'
            f'</g>'
            f'<g transform="rotate(-38 690 660)"><rect x="640" y="648" width="150" height="24" rx="12" fill="{CORAL}"/>'
            f'<path d="M790 648 L826 660 L790 672 Z" fill="#FFE2C8"/><rect x="640" y="648" width="26" height="24" rx="10" fill="{LAVENDER}"/></g>'
            f'<ellipse cx="452" cy="760" rx="32" ry="40" fill="url(#limb)"/><ellipse cx="676" cy="700" rx="30" ry="34" fill="url(#limb)"/></g>')


def confetti():
    bits = [(170, 250, CORAL, 20), (860, 210, MINT, -25), (230, 470, AMBER, 40), (850, 420, LAVENDER, 10),
            (300, 150, MINT, -10), (720, 120, AMBER, 30), (120, 620, LAVENDER, -30), (900, 640, CORAL, 15)]
    out = ''.join(f'<rect x="{x}" y="{y}" width="36" height="18" rx="9" fill="{c}" transform="rotate({r} {x + 18} {y + 9})"/>' for x, y, c, r in bits)
    return out + sparkle(200, 360, 30) + sparkle(820, 300, 36) + sparkle(520, 90, 26, AMBER)


def sweat():
    return ('<path d="M690 520 Q712 556 712 574 A22 22 0 0 1 668 574 Q668 556 690 520 Z" fill="#A9D8F0"/>'
            '<ellipse cx="682" cy="568" rx="6" ry="9" fill="#FFFFFF" opacity="0.8"/>')


def zzz():
    def z(x, y, s, o):
        return (f'<path d="M{x} {y} L{x + s} {y} L{x} {y + s} L{x + s} {y + s}" fill="none" stroke="{LAVENDER}" '
                f'stroke-width="{s * 0.2}" stroke-linecap="round" stroke-linejoin="round" opacity="{o}"/>')
    return z(720, 300, 60, 1) + z(810, 210, 46, 0.85) + z(880, 140, 34, 0.7)


def sound_waves():
    return ''.join(f'<path d="M{820 + i * 34} {560 - i * 22} Q{860 + i * 46} 620 {820 + i * 34} {680 + i * 22}" fill="none" '
                   f'stroke="{MINT}" stroke-width="14" stroke-linecap="round" opacity="{1 - i * 0.25}"/>' for i in range(3))


def motion_lines():
    return ''.join(f'<rect x="{800 + i * 18}" y="{560 + i * 70}" width="{150 - i * 30}" height="16" rx="8" fill="#FFFFFF" opacity="{0.55 - i * 0.12}"/>' for i in range(3))


def _unused_wave_marks():
    return ''.join(f'<path d="{d}" fill="none" stroke="{CREAM}" stroke-width="11" stroke-linecap="round" opacity="0.9"/>'
                   for d in ('M196 470 Q172 502 184 540', 'M154 444 Q122 494 140 556'))


def _unused_chin_hand():
    return '<ellipse cx="592" cy="752" rx="34" ry="28" fill="url(#limb)"/><ellipse cx="584" cy="742" rx="14" ry="8" fill="#FFFDF0" opacity="0.7" filter="url(#soft)"/>'




def chin_hand():
    return '<ellipse cx="588" cy="712" rx="30" ry="26" fill="url(#limb)"/>'


def wave_marks():
    return ''.join(f'<path d="{d}" fill="none" stroke="#FFF4D6" stroke-width="11" stroke-linecap="round" opacity="0.9"/>'
                   for d in ('M206 418 Q184 450 196 488', 'M166 392 Q134 442 152 504'))


TILT = lambda deg: f'rotate({deg} 512 620)'

POSES = {
    # the four official views (brand/nestiy-turnaround.jpg)
    'nestiy-front': {},
    'nestiy-three-quarter': {'view': 'three-quarter'},
    'nestiy-side': {'view': 'side'},
    'nestiy-back': {'view': 'back'},
    # AI assistant states
    'nestiy-hello': {'arms': (150, 18), 'mouth': 'grin', 'top': [wave_marks()]},
    'nestiy-listening': {'view': 'three-quarter', 'transform': TILT(-6), 'mouth': 'small', 'mirror': True, 'top': [sound_waves()]},
    'nestiy-thinking': {'look': (-8, -8), 'brows': 'think', 'mouth': 'small', 'arms': (18, None), 'front': [chin_hand()], 'top': [thought_bubble(700, 170)]},
    'nestiy-talking': {'arms': (70, 18), 'mouth': 'talk', 'top': [speech_bubble(40, 70, 200, 130)]},
    'nestiy-idea': {'eyes': 'wide', 'mouth': 'grin', 'arms': (130, 18), 'top': [bulb(840, 210), sparkle(170, 300, 30), sparkle(260, 200, 18, '#FFE07F')]},
    'nestiy-working': {'look': (6, 8), 'arms': (None, None), 'front': [notebook()]},
    'nestiy-celebrate': {'eyes': 'happy', 'mouth': 'grin', 'arms': (150, 150), 'back': [confetti()]},
    'nestiy-oops': {'brows': 'worry', 'mouth': 'worry', 'arms': (8, 8), 'top': [sweat()]},
    'nestiy-sleeping': {'eyes': 'closed', 'mouth': 'small', 'arms': (6, 6), 'transform': TILT(6), 'top': [zzz()]},
    'nestiy-pointing': {'arms': (92, 18), 'l_len': 74, 'look': (-10, 0), 'top': [sparkle(150, 650, 22)]},
    'nestiy-wink': {'eyes': 'wink', 'mouth': 'grin', 'arms': (110, 18)},
    'nestiy-flying': {'view': 'three-quarter', 'transform': TILT(-14), 'flap': 12, 'eyes': 'happy', 'back': [motion_lines()]},
}


# ---------------- holiday poses (public holidays in calendars) ----------------
# Nestiy stays the hero (same parts, slightly smaller so props fit beside it). Held props go in
# 'front' (character coordinates, before the hero transform); scenery goes in 'back' / 'top'
# (canvas coordinates). Keep props soft, rounded and simple so they read at 20-64 px.
RED, RED_D, GOLD, GOLD_D = '#E8604F', '#C9483D', '#F6C25F', '#DDA03A'
GREEN, GREEN_D, BROWN, PINK = '#74C69B', '#52A97C', '#B98258', '#F5A9C2'

HOLIDAY_DEFS = """
<defs>
  <radialGradient id="flame" cx="0.5" cy="0.7" r="0.6">
    <stop offset="0" stop-color="#FFFBEA"/><stop offset="0.45" stop-color="#FFE07F"/><stop offset="1" stop-color="#F6A54A"/>
  </radialGradient>
  <radialGradient id="warm" cx="0.5" cy="0.5" r="0.5">
    <stop offset="0" stop-color="#FFE7A0" stop-opacity="0.9"/><stop offset="1" stop-color="#FFE7A0" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="moon" cx="0.42" cy="0.38" r="0.65">
    <stop offset="0" stop-color="#FFF6D2"/><stop offset="0.7" stop-color="#FCE5A2"/><stop offset="1" stop-color="#F4CF7E"/>
  </radialGradient>
  <radialGradient id="ball" cx="0.38" cy="0.32" r="0.75">
    <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.55"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0"/>
    <stop offset="1" stop-color="#7A3A2A" stop-opacity="0.18"/>
  </radialGradient>
  <linearGradient id="petal" x1="0" y1="1" x2="0" y2="0">
    <stop offset="0" stop-color="#F48FB0"/><stop offset="1" stop-color="#FDE3EC"/>
  </linearGradient>
  <linearGradient id="lily" x1="0" y1="1" x2="0" y2="0">
    <stop offset="0" stop-color="#E9F3DA"/><stop offset="0.4" stop-color="#FFFFFF"/><stop offset="1" stop-color="#FBF7FF"/>
  </linearGradient>
</defs>
"""


def hero(s=0.84, dx=0, dy=0):
    """Shrink Nestiy a little about its feet (and shift it) to leave room for holiday props."""
    return f'translate({512 + dx} {940 + dy}) scale({s}) translate(-512 -940)'


def arm_tip(side, angle, length=56):
    """Where the hand of arm(side, angle) ends, in character coordinates."""
    if angle > 100:
        length = max(length, 74)
    a, L = math.radians(angle), length + 6
    return (274 - L * math.sin(a), 680 + L * math.cos(a)) if side == 'L' else (750 + L * math.sin(a), 680 + L * math.cos(a))


def hand(x, y, rx=30, ry=27):
    return (f'<ellipse cx="{x:.0f}" cy="{y:.0f}" rx="{rx}" ry="{ry}" fill="url(#limb)"/>'
            f'<ellipse cx="{x - rx * 0.3:.0f}" cy="{y - ry * 0.35:.0f}" rx="{rx * 0.4:.0f}" ry="{ry * 0.28:.0f}" fill="#FFF1E2" opacity="0.7" filter="url(#soft)"/>')


def ball(x, y, r, color, shine=True):
    """A round shape with the same soft top-left light as the character."""
    return (f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}"/>' + (f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#ball)"/>' if shine else ''))


def glow_spot(x, y, r, opacity=1.0):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#warm)" opacity="{opacity}"/>'


def confetti_at(bits):
    return ''.join(f'<rect x="{x - 18}" y="{y - 9}" width="36" height="18" rx="9" fill="{c}" transform="rotate({r} {x} {y})"/>' for x, y, c, r in bits)


def present(x, y, w, h, box=CORAL, ribbon=CREAM, rot=0):
    """Wrapped gift box centred on (x, y) with a lid, a cross ribbon and a two-loop bow."""
    l, t = x - w / 2, y - h / 2
    lid = h * 0.24
    rw = w * 0.16
    return (f'<g transform="rotate({rot} {x} {y})" filter="url(#drop)">'
            f'<rect x="{l + w * 0.04}" y="{t}" width="{w * 0.92}" height="{h}" rx="{w * 0.08}" fill="{box}"/>'
            f'<rect x="{l + w * 0.04}" y="{t}" width="{w * 0.46}" height="{h}" rx="{w * 0.08}" fill="#FFFFFF" opacity="0.12"/>'
            f'<rect x="{l}" y="{t - lid * 0.2}" width="{w}" height="{lid}" rx="{lid * 0.4}" fill="{box}"/>'
            f'<rect x="{l}" y="{t + lid * 0.55}" width="{w}" height="{lid * 0.25}" fill="#7A3A2A" opacity="0.1"/>'
            f'<rect x="{x - rw / 2}" y="{t - lid * 0.2}" width="{rw}" height="{h + lid * 0.2}" fill="{ribbon}"/>'
            f'<ellipse cx="{x - w * 0.17}" cy="{t - lid * 0.55}" rx="{w * 0.2}" ry="{h * 0.13}" fill="{ribbon}" transform="rotate(-18 {x - w * 0.17} {t - lid * 0.55})"/>'
            f'<ellipse cx="{x + w * 0.17}" cy="{t - lid * 0.55}" rx="{w * 0.2}" ry="{h * 0.13}" fill="{ribbon}" transform="rotate(18 {x + w * 0.17} {t - lid * 0.55})"/>'
            f'<ellipse cx="{x - w * 0.17}" cy="{t - lid * 0.55}" rx="{w * 0.09}" ry="{h * 0.05}" fill="#7A3A2A" opacity="0.15" transform="rotate(-18 {x - w * 0.17} {t - lid * 0.55})"/>'
            f'<ellipse cx="{x + w * 0.17}" cy="{t - lid * 0.55}" rx="{w * 0.09}" ry="{h * 0.05}" fill="#7A3A2A" opacity="0.15" transform="rotate(18 {x + w * 0.17} {t - lid * 0.55})"/>'
            f'<circle cx="{x}" cy="{t - lid * 0.45}" r="{w * 0.09}" fill="{ribbon}"/></g>')


def xmas_tree(x, base, h=440):
    """Three rounded tiers, baubles, a sparkle on top (no religious symbols)."""
    top = base - h
    tiers = [(top + 40, top + 0.42 * h, 0.22 * h), (top + 0.24 * h, top + 0.68 * h, 0.30 * h), (top + 0.46 * h, base - 0.12 * h, 0.37 * h)]
    out = (f'<rect x="{x - 26}" y="{base - 0.2 * h}" width="52" height="{0.2 * h}" rx="14" fill="{BROWN}"/>'
           f'<ellipse cx="{x}" cy="{base}" rx="{0.34 * h}" ry="22" fill="#8A4A3E" opacity="0.10"/>')
    for t, b, hw in tiers:
        d = f'M{x} {t} L{x + hw} {b} L{x - hw} {b} Z'
        out += (f'<path d="{d}" fill="{GREEN}" stroke="{GREEN}" stroke-width="44" stroke-linejoin="round"/>'
                f'<path d="M{x - hw - 10} {b + 6} Q{x} {b + 40} {x + hw + 10} {b + 6}" fill="none" stroke="{GREEN_D}" stroke-width="20" stroke-linecap="round"/>'
                f'<path d="M{x} {t} L{x - hw} {b} L{x - hw * 0.3} {b}  Z" fill="#FFFFFF" opacity="0.12"/>')
    for bx, by, c in ((-0.13, 0.36, CORAL), (0.12, 0.55, AMBER), (-0.18, 0.66, LAVENDER), (0.2, 0.8, CORAL), (-0.05, 0.84, AMBER), (0.04, 0.24, LAVENDER)):
        out += ball(x + bx * h, top + by * h, 0.045 * h, c)
    return (glow_spot(x, top + 30, 90, 0.8) + out + sparkle(x, top + 4, 0.12 * h, AMBER) + sparkle(x, top + 4, 0.05 * h, CREAM))


def firework(x, y, r, color, n=10):
    rays = ''.join(f'<line x1="{x + r * 0.42 * math.cos(a):.0f}" y1="{y + r * 0.42 * math.sin(a):.0f}" '
                   f'x2="{x + r * 0.82 * math.cos(a):.0f}" y2="{y + r * 0.82 * math.sin(a):.0f}" stroke="{color}" stroke-width="{r * 0.11:.0f}" stroke-linecap="round"/>'
                   f'<circle cx="{x + r * math.cos(a):.0f}" cy="{y + r * math.sin(a):.0f}" r="{r * 0.07:.0f}" fill="{color}"/>'
                   for a in [2 * math.pi * i / n for i in range(n)])
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}" opacity="0.12"/>{rays}<circle cx="{x}" cy="{y}" r="{r * 0.12:.0f}" fill="{color}"/>'


def sparkler(hx, hy, tx, ty):
    """A stick held at (hx, hy) with a starry burst at (tx, ty)."""
    rays = ''.join(f'<line x1="{tx}" y1="{ty}" x2="{tx + 70 * math.cos(a):.0f}" y2="{ty + 70 * math.sin(a):.0f}" stroke="{AMBER}" stroke-width="7" stroke-linecap="round" opacity="0.9"/>'
                   for a in [math.radians(d) for d in range(0, 360, 30)])
    return (f'<line x1="{hx}" y1="{hy}" x2="{tx}" y2="{ty}" stroke="#9A8C86" stroke-width="10" stroke-linecap="round"/>'
            f'{glow_spot(tx, ty, 120)}{rays}{sparkle(tx, ty, 58, "#FFE07F")}{sparkle(tx, ty, 26, "#FFFFFF")}'
            f'{sparkle(tx + 82, ty - 54, 18, AMBER)}{sparkle(tx - 64, ty - 76, 14, CORAL)}{sparkle(tx + 70, ty + 66, 14, "#FFE07F")}')


def lantern(x, y, rx=78, ry=64, color=RED, trim=GOLD, string=0):
    """Round paper lantern centred on (x, y): ribs, gold caps, tassel; string = length of hanging cord."""
    ribs = ''.join(f'<ellipse cx="{x}" cy="{y}" rx="{rx * k:.0f}" ry="{ry}" fill="none" stroke="#7A3A2A" stroke-opacity="0.16" stroke-width="5"/>' for k in (0.3, 0.68))
    cord = f'<line x1="{x}" y1="{y - ry - 14 - string}" x2="{x}" y2="{y - ry - 10}" stroke="{GOLD_D}" stroke-width="6" stroke-linecap="round"/>' if string else ''
    return (f'{glow_spot(x, y, rx * 1.7, 0.7)}{cord}'
            f'<rect x="{x - rx * 0.42}" y="{y - ry - 16}" width="{rx * 0.84}" height="26" rx="9" fill="{trim}"/>'
            f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{color}"/>{ribs}'
            f'<ellipse cx="{x - rx * 0.32}" cy="{y - ry * 0.3}" rx="{rx * 0.28}" ry="{ry * 0.36}" fill="#FFF4D6" opacity="0.45" filter="url(#soft)"/>'
            f'<rect x="{x - rx * 0.42}" y="{y + ry - 10}" width="{rx * 0.84}" height="26" rx="9" fill="{trim}"/>'
            f'<path d="M{x - 10} {y + ry + 14} L{x - 16} {y + ry + 64} L{x + 16} {y + ry + 64} L{x + 10} {y + ry + 14} Z" fill="{trim}"/>')


def hongbao(x, y, w=150, h=190, rot=0):
    """Red envelope with a gold flap and a plain gold seal (no characters)."""
    l, t = x - w / 2, y - h / 2
    return (f'<g transform="rotate({rot} {x} {y})" filter="url(#drop)">'
            f'<rect x="{l}" y="{t}" width="{w}" height="{h}" rx="18" fill="{RED}"/>'
            f'<path d="M{l + 4} {t + 18} Q{x} {t + h * 0.48} {l + w - 4} {t + 18} L{l + w - 4} {t + 10} Q{x} {t - 4} {l + 4} {t + 10} Z" fill="{RED_D}"/>'
            f'<path d="M{l + 6} {t + 16} Q{x} {t + h * 0.46} {l + w - 6} {t + 16}" fill="none" stroke="{GOLD}" stroke-width="6"/>'
            f'<circle cx="{x}" cy="{t + h * 0.42}" r="{w * 0.17}" fill="{GOLD}"/><circle cx="{x}" cy="{t + h * 0.42}" r="{w * 0.09}" fill="none" stroke="{GOLD_D}" stroke-width="5"/>'
            f'<rect x="{l + w * 0.2}" y="{t + h * 0.74}" width="{w * 0.6}" height="10" rx="5" fill="{GOLD}" opacity="0.7"/></g>')


def coin(x, y, r=40):
    return (f'<circle cx="{x}" cy="{y + 6}" r="{r}" fill="{GOLD_D}"/><circle cx="{x}" cy="{y}" r="{r}" fill="{GOLD}"/>'
            f'<circle cx="{x}" cy="{y}" r="{r * 0.72:.0f}" fill="none" stroke="{GOLD_D}" stroke-width="5"/>'
            f'<rect x="{x - r * 0.2:.0f}" y="{y - r * 0.2:.0f}" width="{r * 0.4:.0f}" height="{r * 0.4:.0f}" rx="3" fill="{GOLD_D}"/>'
            f'<ellipse cx="{x - r * 0.4:.0f}" cy="{y - r * 0.45:.0f}" rx="{r * 0.2:.0f}" ry="{r * 0.1:.0f}" fill="#FFFFFF" opacity="0.6"/>')


def blossom(x, y, r=30, color=PINK, centre=AMBER):
    """Five-petal flower (plum blossom / spring flower)."""
    petals = ''.join(f'<circle cx="{x + r * 0.62 * math.cos(a):.0f}" cy="{y + r * 0.62 * math.sin(a):.0f}" r="{r * 0.5:.0f}" fill="{color}"/>'
                     for a in [math.radians(-90 + 72 * i) for i in range(5)])
    return petals + f'<circle cx="{x}" cy="{y}" r="{r * 0.3:.0f}" fill="{centre}"/>'


def plum_branch(x, y, s=1.0):
    b = f'M{x} {y} Q{x + 120 * s} {y - 10 * s} {x + 230 * s} {y - 80 * s} M{x + 120 * s} {y - 8 * s} Q{x + 150 * s} {y + 50 * s} {x + 200 * s} {y + 70 * s}'
    return (f'<path d="{b}" fill="none" stroke="{BROWN}" stroke-width="{14 * s:.0f}" stroke-linecap="round"/>'
            + blossom(x + 230 * s, y - 80 * s, 36 * s) + blossom(x + 150 * s, y - 30 * s, 30 * s, '#F7BFD2')
            + blossom(x + 200 * s, y + 70 * s, 32 * s) + blossom(x + 60 * s, y - 4 * s, 24 * s, '#F7BFD2')
            + f'<circle cx="{x + 260 * s:.0f}" cy="{y - 10 * s:.0f}" r="{12 * s:.0f}" fill="{PINK}"/>')


def diya(x, y, w=200, flame=1.0):
    """Clay oil lamp: a shallow bowl with a pinched spout and a glowing flame."""
    h = w * 0.36
    fx, fy = x + w * 0.36, y - h * 0.32
    fh = 96 * flame * w / 200
    return (glow_spot(fx, fy - fh * 0.5, fh * 1.6) +
            f'<path d="M{x - w / 2} {y - h * 0.3} Q{x - w / 2} {y + h * 0.75} {x} {y + h * 0.75} Q{x + w * 0.4} {y + h * 0.75} {x + w * 0.5} {y - h * 0.15} '
            f'L{x + w * 0.56} {y - h * 0.38} Q{x + w * 0.4} {y - h * 0.3} {x + w * 0.3} {y - h * 0.3} Z" fill="#D9784A"/>'
            f'<ellipse cx="{x - w * 0.02}" cy="{y - h * 0.3}" rx="{w * 0.48}" ry="{h * 0.2}" fill="#B85E37"/>'
            f'<ellipse cx="{x - w * 0.04}" cy="{y - h * 0.28}" rx="{w * 0.4}" ry="{h * 0.12}" fill="#F2B34C"/>'
            + ''.join(f'<circle cx="{x + dx * w:.0f}" cy="{y + h * 0.3:.0f}" r="{w * 0.035:.0f}" fill="{c}"/>' for dx, c in ((-0.3, AMBER), (-0.15, CREAM), (0, AMBER), (0.15, CREAM), (0.28, AMBER)))
            + f'<path d="M{x - w * 0.38} {y + h * 0.05} Q{x - w * 0.2} {y + h * 0.5} {x + w * 0.1} {y + h * 0.45}" fill="none" stroke="#FFFFFF" stroke-opacity="0.25" stroke-width="{w * 0.04:.0f}" stroke-linecap="round"/>'
            f'<path d="M{fx} {fy - fh} Q{fx + fh * 0.42} {fy - fh * 0.35} {fx + fh * 0.3} {fy - fh * 0.08} Q{fx} {fy + fh * 0.12} {fx - fh * 0.3} {fy - fh * 0.08} Q{fx - fh * 0.42} {fy - fh * 0.35} {fx} {fy - fh} Z" fill="url(#flame)"/>')


def rangoli(x, y, rx=330):
    """A flat ring of petals and dots on the ground (seen at an angle)."""
    ry = rx * 0.26
    out = f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="#FCE3C4" opacity="0.6"/>'
    cols = (CORAL, AMBER, MINT, LAVENDER, PINK)
    for i in range(16):
        a = 2 * math.pi * i / 16
        px, py = x + rx * 0.82 * math.cos(a), y + ry * 0.82 * math.sin(a)
        out += f'<ellipse cx="{px:.0f}" cy="{py:.0f}" rx="{rx * 0.09:.0f}" ry="{ry * 0.16:.0f}" fill="{cols[i % 5]}" transform="rotate({math.degrees(math.atan2(math.sin(a) * ry, math.cos(a) * rx)):.0f} {px:.0f} {py:.0f})"/>'
        qx, qy = x + rx * 0.97 * math.cos(a + 0.2), y + ry * 0.97 * math.sin(a + 0.2)
        out += f'<circle cx="{qx:.0f}" cy="{qy:.0f}" r="{rx * 0.022:.0f}" fill="{cols[(i + 2) % 5]}"/>'
    return out


def crescent(x, y, r=86, color=GOLD):
    """Crescent moon opening to the upper right (outer circle minus an offset circle)."""
    ox, oy, r2 = x + r * 0.45, y - r * 0.32, r * 0.86
    d = math.hypot(ox - x, oy - y)
    a = (r * r - r2 * r2 + d * d) / (2 * d)
    hh = math.sqrt(r * r - a * a)
    mx, my = x + a * (ox - x) / d, y + a * (oy - y) / d
    p1 = (mx + hh * (oy - y) / d, my - hh * (ox - x) / d)
    p2 = (mx - hh * (oy - y) / d, my + hh * (ox - x) / d)
    path = (f'M{p1[0]:.1f} {p1[1]:.1f} A{r} {r} 0 1 0 {p2[0]:.1f} {p2[1]:.1f} A{r2:.1f} {r2:.1f} 0 1 1 {p1[0]:.1f} {p1[1]:.1f} Z')
    return glow_spot(x - r * 0.2, y + r * 0.1, r * 1.8, 0.8) + f'<path d="{path}" fill="{color}"/>'


def fanous(x, y, s=1.0):
    """Hanging lantern with a domed top, glowing glass panels and a pointed base."""
    def S(v):
        return v * s
    return (f'<line x1="{x}" y1="0" x2="{x}" y2="{y - S(96)}" stroke="{GOLD_D}" stroke-width="{S(6)}" stroke-linecap="round"/>'
            f'<circle cx="{x}" cy="{y - S(100)}" r="{S(12)}" fill="none" stroke="{GOLD_D}" stroke-width="{S(6)}"/>'
            + glow_spot(x, y + S(10), S(150), 0.9) +
            f'<path d="M{x - S(56)} {y - S(40)} Q{x} {y - S(130)} {x + S(56)} {y - S(40)} Z" fill="{GOLD}"/>'
            f'<rect x="{x - S(64)}" y="{y - S(46)}" width="{S(128)}" height="{S(20)}" rx="{S(8)}" fill="{GOLD_D}"/>'
            f'<path d="M{x - S(54)} {y - S(26)} L{x + S(54)} {y - S(26)} L{x + S(46)} {y + S(64)} L{x - S(46)} {y + S(64)} Z" fill="#FFE59A"/>'
            f'<path d="M{x - S(54)} {y - S(26)} L{x + S(54)} {y - S(26)} L{x + S(46)} {y + S(64)} L{x - S(46)} {y + S(64)} Z" fill="none" stroke="{GOLD_D}" stroke-width="{S(9)}" stroke-linejoin="round"/>'
            f'<line x1="{x}" y1="{y - S(26)}" x2="{x}" y2="{y + S(64)}" stroke="{GOLD_D}" stroke-width="{S(7)}"/>'
            f'<ellipse cx="{x - S(26)}" cy="{y + S(16)}" rx="{S(12)}" ry="{S(26)}" fill="#FFFFFF" opacity="0.55"/>'
            f'<path d="M{x - S(50)} {y + S(62)} L{x + S(50)} {y + S(62)} L{x} {y + S(124)} Z" fill="{GOLD}" stroke="{GOLD}" stroke-width="{S(10)}" stroke-linejoin="round"/>')


def ketupat(x, y, r=92):
    """Woven palm-leaf parcel: a diamond with a two-tone weave and two leaf tails."""
    d = f'M{x} {y - r} L{x + r} {y} L{x} {y + r} L{x - r} {y} Z'
    weave = ''.join(f'<line x1="{x - r / 2 + i * r / 4:.0f}" y1="{y - r / 2 - i * r / 4:.0f}" x2="{x + r / 2 + i * r / 4:.0f}" y2="{y + r / 2 - i * r / 4:.0f}" stroke="#E7F2B8" stroke-width="{r * 0.13:.0f}"/>'
                    for i in (-1, 1))
    weave += ''.join(f'<line x1="{x - r / 2 + i * r / 4:.0f}" y1="{y + r / 2 + i * r / 4:.0f}" x2="{x + r / 2 + i * r / 4:.0f}" y2="{y - r / 2 + i * r / 4:.0f}" stroke="{GREEN_D}" stroke-width="{r * 0.1:.0f}" opacity="0.7"/>'
                     for i in (-1, 1))
    return (f'<path d="M{x + r * 0.5} {y - r * 0.5} Q{x + r * 1.2} {y - r * 0.9} {x + r * 1.7} {y - r * 0.5}" fill="none" stroke="{GREEN}" stroke-width="{r * 0.16:.0f}" stroke-linecap="round"/>'
            f'<path d="M{x + r * 0.5} {y - r * 0.5} Q{x + r * 1.1} {y - r * 0.55} {x + r * 1.55} {y - r * 0.05}" fill="none" stroke="{GREEN_D}" stroke-width="{r * 0.13:.0f}" stroke-linecap="round"/>'
            f'<g filter="url(#drop)"><path d="{d}" fill="{GREEN}" stroke="{GREEN}" stroke-width="{r * 0.2:.0f}" stroke-linejoin="round"/></g>'
            f'<clipPath id="kc{x}{y}"><path d="{d}"/></clipPath><g clip-path="url(#kc{x}{y})">{weave}</g>'
            f'<path d="M{x} {y - r} L{x - r} {y} L{x} {y + r} Z" fill="#FFFFFF" opacity="0.12"/>')


def lotus(x, y, s=1.0):
    """Lotus flower seen from the front, petals pink fading to white, on a small leaf."""
    def P(cx, cy, rx, ry, rot):
        return f'<ellipse cx="{x + cx * s:.0f}" cy="{y + cy * s:.0f}" rx="{rx * s:.0f}" ry="{ry * s:.0f}" fill="url(#petal)" transform="rotate({rot} {x + cx * s:.0f} {y + cy * s:.0f})"/>'
    return (f'<ellipse cx="{x}" cy="{y + 46 * s:.0f}" rx="{130 * s:.0f}" ry="{30 * s:.0f}" fill="{GREEN}"/>'
            f'<ellipse cx="{x}" cy="{y + 40 * s:.0f}" rx="{100 * s:.0f}" ry="{14 * s:.0f}" fill="{GREEN_D}" opacity="0.4"/>'
            + P(-86, 10, 26, 54, -64) + P(86, 10, 26, 54, 64) + P(-54, -14, 28, 66, -34) + P(54, -14, 28, 66, 34) + P(0, -30, 32, 74, 0)
            + f'<ellipse cx="{x}" cy="{y + 22 * s:.0f}" rx="{44 * s:.0f}" ry="{20 * s:.0f}" fill="#FFE07F"/>')


def paper_lantern(x, y, s=1.0, color='#FFF0C9', string=120):
    return lantern(x, y, 66 * s, 74 * s, color, '#F2B5A0', string)


def egg(x, y, rx, ry, color, band, rot=0, dots=CREAM):
    """Decorated egg: base colour, a zigzag band and dots."""
    zig = ' '.join(f'L{x - rx + i * rx / 3:.0f} {y + (-10 if i % 2 else 10) * ry / 80:.0f}' for i in range(1, 7))
    return (f'<g transform="rotate({rot} {x} {y})"><ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{color}"/>'
            f'<clipPath id="ec{x}{y}"><ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}"/></clipPath>'
            f'<g clip-path="url(#ec{x}{y})"><path d="M{x - rx} {y} {zig}" fill="none" stroke="{band}" stroke-width="{ry * 0.16:.0f}" stroke-linejoin="round"/>'
            f'<rect x="{x - rx}" y="{y - ry * 0.55:.0f}" width="{2 * rx}" height="{ry * 0.1:.0f}" fill="{band}" opacity="0.8"/></g>'
            + ''.join(f'<circle cx="{x + dx * rx:.0f}" cy="{y + ry * 0.48:.0f}" r="{rx * 0.1:.0f}" fill="{dots}"/>' for dx in (-0.45, 0, 0.45))
            + f'<ellipse cx="{x - rx * 0.35:.0f}" cy="{y - ry * 0.45:.0f}" rx="{rx * 0.18:.0f}" ry="{ry * 0.14:.0f}" fill="#FFFFFF" opacity="0.6"/></g>')


def basket(x, y, w=230):
    """Little woven basket with three decorated eggs and a handle."""
    h = w * 0.42
    l, t = x - w / 2, y - h / 2
    return (f'<path d="M{l + 16} {t} Q{x} {t - w * 0.85} {l + w - 16} {t}" fill="none" stroke="#C9935E" stroke-width="{w * 0.07:.0f}" stroke-linecap="round"/>'
            + egg(x - w * 0.24, t - 10, w * 0.15, w * 0.2, LAVENDER, AMBER, -14) + egg(x + w * 0.24, t - 10, w * 0.15, w * 0.2, MINT, CORAL, 14)
            + egg(x, t - 24, w * 0.16, w * 0.21, PINK, '#FFFFFF') +
            f'<g filter="url(#drop)"><path d="M{l} {t} L{l + w} {t} L{l + w * 0.88} {t + h} Q{x} {t + h + 14} {l + w * 0.12} {t + h} Z" fill="#E2AC72" stroke="#E2AC72" stroke-width="16" stroke-linejoin="round"/></g>'
            + ''.join(f'<line x1="{l + w * 0.06}" y1="{t + h * k:.0f}" x2="{l + w * 0.94}" y2="{t + h * k:.0f}" stroke="#C9935E" stroke-width="{w * 0.03:.0f}" stroke-linecap="round"/>' for k in (0.33, 0.66))
            + f'<rect x="{l - 8}" y="{t - 10}" width="{w + 16}" height="{w * 0.09:.0f}" rx="{w * 0.045:.0f}" fill="#D29A60"/>')


def tulip(x, y, h=150, color=CORAL):
    return (f'<path d="M{x} {y} Q{x - 6} {y - h * 0.5} {x} {y - h}" fill="none" stroke="{GREEN_D}" stroke-width="10" stroke-linecap="round"/>'
            f'<path d="M{x} {y - 10} Q{x - 44} {y - h * 0.3} {x - 30} {y - h * 0.62} Q{x - 8} {y - h * 0.4} {x} {y - 10} Z" fill="{GREEN}"/>'
            f'<path d="M{x - 30} {y - h - 30} L{x - 15} {y - h - 6} L{x} {y - h - 34} L{x + 15} {y - h - 6} L{x + 30} {y - h - 30} '
            f'Q{x + 34} {y - h + 30} {x} {y - h + 34} Q{x - 34} {y - h + 30} {x - 30} {y - h - 30} Z" fill="{color}" stroke="{color}" stroke-width="8" stroke-linejoin="round"/>'
            f'<ellipse cx="{x - 12}" cy="{y - h - 4}" rx="7" ry="16" fill="#FFFFFF" opacity="0.35"/>')


def lily(x, y, r=56, rot=0):
    """White lily seen from the front: six pointed petals, a pale green throat and stamens."""
    petals = ''.join(f'<path d="M{x} {y} Q{x + r * 0.42} {y - r * 0.5} {x} {y - r} Q{x - r * 0.42} {y - r * 0.5} {x} {y} Z" fill="url(#lily)" stroke="#D9D2EA" stroke-width="4" '
                     f'transform="rotate({rot + 60 * i} {x} {y})"/>' for i in range(6))
    stamens = ''.join(f'<line x1="{x}" y1="{y}" x2="{x + r * 0.42 * math.cos(a):.0f}" y2="{y + r * 0.42 * math.sin(a):.0f}" stroke="#B7D38F" stroke-width="4"/>'
                      f'<ellipse cx="{x + r * 0.46 * math.cos(a):.0f}" cy="{y + r * 0.46 * math.sin(a):.0f}" rx="{r * 0.09:.0f}" ry="{r * 0.05:.0f}" fill="#E8A447"/>'
                      for a in [math.radians(rot - 90 + 60 * i + 30) for i in range(6)])
    return petals + f'<circle cx="{x}" cy="{y}" r="{r * 0.2:.0f}" fill="#DCEFC4"/>' + stamens


def lily_bouquet(x, y):
    stems = ''.join(f'<path d="M{x + dx} {y + 110} Q{x + dx * 0.6} {y + 30} {x + tx} {y + ty}" fill="none" stroke="{GREEN_D}" stroke-width="10" stroke-linecap="round"/>'
                    for dx, tx, ty in ((-10, -86, -26), (0, 0, -52), (10, 86, -26)))
    leaves = (f'<path d="M{x - 6} {y + 70} Q{x - 90} {y + 40} {x - 120} {y + 70} Q{x - 70} {y + 90} {x - 6} {y + 70} Z" fill="{GREEN}"/>'
              f'<path d="M{x + 6} {y + 70} Q{x + 90} {y + 40} {x + 120} {y + 70} Q{x + 70} {y + 90} {x + 6} {y + 70} Z" fill="{GREEN}"/>')
    return (stems + leaves + lily(x - 86, y - 26, 52, -12) + lily(x + 86, y - 26, 52, 12) + lily(x, y - 52, 56) +
            f'<rect x="{x - 30}" y="{y + 84}" width="60" height="26" rx="10" fill="{LAVENDER}"/>')


def moon(x, y, r):
    return (glow_spot(x, y, r * 1.6, 0.9) + f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#moon)"/>'
            f'<circle cx="{x + r * 0.3:.0f}" cy="{y - r * 0.25:.0f}" r="{r * 0.14:.0f}" fill="#F1D48C" opacity="0.55"/>'
            f'<circle cx="{x - r * 0.2:.0f}" cy="{y + r * 0.35:.0f}" r="{r * 0.1:.0f}" fill="#F1D48C" opacity="0.5"/>'
            f'<circle cx="{x + r * 0.45:.0f}" cy="{y + r * 0.3:.0f}" r="{r * 0.07:.0f}" fill="#F1D48C" opacity="0.5"/>')


def mooncake(x, y, r=70):
    """Golden mooncake with a scalloped rim and a pressed flower pattern (no characters)."""
    rim = ''.join(f'<circle cx="{x + r * math.cos(a):.0f}" cy="{y + r * math.sin(a):.0f}" r="{r * 0.2:.0f}" fill="#D98F45"/>' for a in [2 * math.pi * i / 14 for i in range(14)])
    flower = ''.join(f'<ellipse cx="{x + r * 0.32 * math.cos(a):.0f}" cy="{y + r * 0.32 * math.sin(a):.0f}" rx="{r * 0.2:.0f}" ry="{r * 0.1:.0f}" fill="none" stroke="#C97A35" stroke-width="5" '
                     f'transform="rotate({math.degrees(a):.0f} {x + r * 0.32 * math.cos(a):.0f} {y + r * 0.32 * math.sin(a):.0f})"/>' for a in [2 * math.pi * i / 6 for i in range(6)])
    return (f'<g filter="url(#drop)">{rim}<circle cx="{x}" cy="{y}" r="{r}" fill="#D98F45"/></g>'
            f'<circle cx="{x}" cy="{y}" r="{r * 0.82:.0f}" fill="#E9A85A"/><circle cx="{x}" cy="{y}" r="{r * 0.66:.0f}" fill="none" stroke="#C97A35" stroke-width="5"/>'
            f'{flower}<circle cx="{x}" cy="{y}" r="{r * 0.1:.0f}" fill="#C97A35"/>'
            f'<ellipse cx="{x - r * 0.42:.0f}" cy="{y - r * 0.46:.0f}" rx="{r * 0.2:.0f}" ry="{r * 0.1:.0f}" fill="#FFFFFF" opacity="0.45" transform="rotate(-35 {x - r * 0.42:.0f} {y - r * 0.46:.0f})"/>')


def lantern_on_stick(hx, hy, ex, ey, color=CORAL):
    return (f'<line x1="{hx}" y1="{hy}" x2="{ex}" y2="{ey}" stroke="{BROWN}" stroke-width="12" stroke-linecap="round"/>'
            + lantern(ex, ey + 150, 70, 64, color, GOLD, 60))


def pennant(x, y, flagw=190, flagh=140, stick=360):
    """Generic two-tone pennant on a stick (no national design). (x, y) = bottom of the stick."""
    tx, ty = x, y - stick
    top = f'M{tx} {ty} Q{tx + flagw * 0.5} {ty - 24} {tx + flagw} {ty + flagh * 0.5} L{tx} {ty + flagh * 0.5} Z'
    low = f'M{tx} {ty + flagh * 0.5} L{tx + flagw} {ty + flagh * 0.5} Q{tx + flagw * 0.5} {ty + flagh * 0.62} {tx} {ty + flagh} Z'
    return (f'<line x1="{x}" y1="{y}" x2="{tx}" y2="{ty - 12}" stroke="{BROWN}" stroke-width="12" stroke-linecap="round"/>'
            f'<circle cx="{tx}" cy="{ty - 16}" r="13" fill="{GOLD}"/>'
            f'<g filter="url(#drop)"><path d="{top}" fill="{CORAL}" stroke="{CORAL}" stroke-width="10" stroke-linejoin="round"/>'
            f'<path d="{low}" fill="#FFD9C2" stroke="#FFD9C2" stroke-width="10" stroke-linejoin="round"/></g>')


def bunting(y=40, sag=70, n=8):
    cols = (CORAL, AMBER, MINT, LAVENDER, '#FFD9C2')
    out = f'<path d="M-20 {y} Q512 {y + 2 * sag} 1044 {y}" fill="none" stroke="#C9A58E" stroke-width="6"/>'
    for i in range(n):
        t = (i + 0.5) / n
        x = -20 + 1064 * t
        yy = (1 - t) ** 2 * y + 2 * (1 - t) * t * (y + 2 * sag) + t * t * y
        out += f'<path d="M{x - 34:.0f} {yy - 2:.0f} L{x + 34:.0f} {yy - 2:.0f} L{x:.0f} {yy + 74:.0f} Z" fill="{cols[i % 5]}" stroke="{cols[i % 5]}" stroke-width="10" stroke-linejoin="round"/>'
    return out


def mug(x, y, w=120, color=MINT):
    h = w * 1.0
    l, t = x - w / 2, y - h / 2
    steam = ''.join(f'<path d="M{x + dx} {t - 16} q-22 -34 0 -64 q22 -30 0 -62" fill="none" stroke="#FFFFFF" stroke-width="12" stroke-linecap="round" opacity="0.85"/>'
                    for dx in (-22, 24))
    return (f'<path d="M{l + w - 6} {t + h * 0.25} q{w * 0.42} 0 {w * 0.38} {h * 0.3} q-4 {h * 0.26} -{w * 0.38} {h * 0.24}" fill="none" stroke="{color}" stroke-width="{w * 0.14:.0f}" stroke-linecap="round"/>'
            f'<g filter="url(#drop)"><rect x="{l}" y="{t}" width="{w}" height="{h}" rx="{w * 0.2}" fill="{color}"/></g>'
            f'<ellipse cx="{x}" cy="{t + 8}" rx="{w / 2 - 8}" ry="12" fill="#B07850"/>'
            f'<rect x="{l + 12}" y="{t + 28}" width="{w * 0.18:.0f}" height="{h * 0.56:.0f}" rx="8" fill="#FFFFFF" opacity="0.3"/>'
            f'<circle cx="{x + w * 0.08}" cy="{y + h * 0.12}" r="{w * 0.14:.0f}" fill="#FFFFFF" opacity="0.5"/>' + steam)


def sun(x, y, r=60):
    rays = ''.join(f'<line x1="{x + r * 1.3 * math.cos(a):.0f}" y1="{y + r * 1.3 * math.sin(a):.0f}" x2="{x + r * 1.7 * math.cos(a):.0f}" y2="{y + r * 1.7 * math.sin(a):.0f}" stroke="{AMBER}" stroke-width="{r * 0.2:.0f}" stroke-linecap="round"/>'
                   for a in [2 * math.pi * i / 8 for i in range(8)])
    return glow_spot(x, y, r * 2.2) + rays + ball(x, y, r, '#FFD66B')


def toolbox(x, y, w=180):
    h = w * 0.5
    l, t = x - w / 2, y - h / 2
    return (f'<path d="M{x - w * 0.22} {t + 4} L{x - w * 0.22} {t - h * 0.36} L{x + w * 0.22} {t - h * 0.36} L{x + w * 0.22} {t + 4}" fill="none" stroke="#7E8A99" stroke-width="{w * 0.07:.0f}" stroke-linejoin="round"/>'
            f'<g filter="url(#drop)"><rect x="{l}" y="{t}" width="{w}" height="{h}" rx="{w * 0.1}" fill="{CORAL}"/></g>'
            f'<rect x="{l}" y="{t + h * 0.3}" width="{w}" height="{h * 0.12:.0f}" fill="#7A3A2A" opacity="0.15"/>'
            f'<rect x="{x - w * 0.08}" y="{t + h * 0.24}" width="{w * 0.16}" height="{h * 0.24:.0f}" rx="5" fill="{GOLD}"/>')


def pie(x, y, rx=130):
    """Pumpkin pie seen from slightly above: dish, crimped crust, filling and a cream dollop."""
    ry = rx * 0.42
    crimp = ''.join(f'<circle cx="{x + rx * 0.93 * math.cos(a):.0f}" cy="{y + ry * 0.93 * math.sin(a):.0f}" r="{rx * 0.1:.0f}" fill="#F2C27E"/>' for a in [2 * math.pi * i / 18 for i in range(18)])
    return (f'<g filter="url(#drop)"><path d="M{x - rx} {y} L{x - rx * 0.86} {y + ry * 0.9} Q{x} {y + ry * 1.5} {x + rx * 0.86} {y + ry * 0.9} L{x + rx} {y} Z" fill="#B9C8E8"/>'
            f'<ellipse cx="{x}" cy="{y}" rx="{rx + 8}" ry="{ry + 6}" fill="#D3DDF2"/></g>{crimp}'
            f'<ellipse cx="{x}" cy="{y}" rx="{rx * 0.82:.0f}" ry="{ry * 0.76:.0f}" fill="#E58A3E"/>'
            f'<ellipse cx="{x - rx * 0.2:.0f}" cy="{y - ry * 0.2:.0f}" rx="{rx * 0.4:.0f}" ry="{ry * 0.3:.0f}" fill="#F2A65A" opacity="0.7"/>'
            f'<ellipse cx="{x}" cy="{y - 4}" rx="{rx * 0.22:.0f}" ry="{ry * 0.36:.0f}" fill="#FFFDF5"/><ellipse cx="{x}" cy="{y - ry * 0.3:.0f}" rx="{rx * 0.12:.0f}" ry="{ry * 0.26:.0f}" fill="#FFFFFF"/>')


def leaf(x, y, r, color, rot):
    return (f'<g transform="rotate({rot} {x} {y})"><path d="M{x} {y - r} Q{x + r * 0.75} {y - r * 0.2} {x} {y + r} Q{x - r * 0.75} {y - r * 0.2} {x} {y - r} Z" fill="{color}"/>'
            f'<line x1="{x}" y1="{y - r * 0.7}" x2="{x}" y2="{y + r * 1.25}" stroke="#9A5A34" stroke-width="{max(3, r * 0.08):.0f}" stroke-linecap="round" opacity="0.6"/></g>')


def pumpkin(x, y, r=70):
    return (f'<path d="M{x} {y - r * 0.8} Q{x + 6} {y - r * 1.2} {x + r * 0.3} {y - r * 1.3}" fill="none" stroke="#7C9A4F" stroke-width="{r * 0.18:.0f}" stroke-linecap="round"/>'
            f'<g filter="url(#drop)"><ellipse cx="{x - r * 0.45:.0f}" cy="{y}" rx="{r * 0.6:.0f}" ry="{r * 0.82:.0f}" fill="#E8893F"/>'
            f'<ellipse cx="{x + r * 0.45:.0f}" cy="{y}" rx="{r * 0.6:.0f}" ry="{r * 0.82:.0f}" fill="#E8893F"/>'
            f'<ellipse cx="{x}" cy="{y}" rx="{r * 0.55:.0f}" ry="{r * 0.88:.0f}" fill="#F29D50"/></g>'
            f'<ellipse cx="{x - r * 0.15:.0f}" cy="{y - r * 0.35:.0f}" rx="{r * 0.15:.0f}" ry="{r * 0.28:.0f}" fill="#FFFFFF" opacity="0.3"/>')


def puff(x, y, r, color):
    """A soft cloud of colour powder."""
    return (f'<g opacity="0.9"><circle cx="{x}" cy="{y}" r="{r * 1.25:.0f}" fill="{color}" opacity="0.5" filter="url(#blur18)"/>'
            f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}" opacity="0.75"/><circle cx="{x + r * 0.55:.0f}" cy="{y - r * 0.4:.0f}" r="{r * 0.62:.0f}" fill="{color}" opacity="0.75"/>'
            f'<circle cx="{x - r * 0.6:.0f}" cy="{y + r * 0.2:.0f}" r="{r * 0.55:.0f}" fill="{color}" opacity="0.75"/>'
            f'<circle cx="{x + r * 1.15:.0f}" cy="{y + r * 0.5:.0f}" r="{r * 0.16:.0f}" fill="{color}"/><circle cx="{x - r * 1.05:.0f}" cy="{y - r * 0.6:.0f}" r="{r * 0.12:.0f}" fill="{color}"/></g>')


def splash(x, y, r, color):
    return (f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}" opacity="0.85"/>'
            f'<circle cx="{x + r * 1.1:.0f}" cy="{y - r * 0.6:.0f}" r="{r * 0.32:.0f}" fill="{color}" opacity="0.85"/>'
            f'<circle cx="{x - r * 0.9:.0f}" cy="{y + r * 0.9:.0f}" r="{r * 0.26:.0f}" fill="{color}" opacity="0.85"/>')


def popper(hx, hy, ang=-50, L=150):
    """Party popper held at (hx, hy), pointing at angle ang (degrees, 0 = right), with streamers."""
    return (f'<g transform="rotate({ang} {hx} {hy})">'
            f'<path d="M{hx - 10} {hy} L{hx + L} {hy - 46} L{hx + L} {hy + 46} Z" fill="{LAVENDER}" stroke="{LAVENDER}" stroke-width="16" stroke-linejoin="round"/>'
            + ''.join(f'<path d="M{hx + L * k} {hy - 46 * k - 4} L{hx + L * k + 22} {hy - 46 * (k + 0.15) - 4} L{hx + L * k + 22} {hy + 46 * (k + 0.15) + 4} L{hx + L * k} {hy + 46 * k + 4} Z" fill="{AMBER}"/>' for k in (0.35, 0.7))
            + f'<ellipse cx="{hx + L}" cy="{hy}" rx="16" ry="50" fill="#9C86E0"/>'
            + ''.join(f'<path d="M{hx + L + 14} {hy + dy} q{50} {dy * 0.6 - 30} {90} {dy * 1.2} t{80} {dy * 0.6}" fill="none" stroke="{c}" stroke-width="10" stroke-linecap="round"/>'
                      for dy, c in ((-34, CORAL), (0, MINT), (34, AMBER)))
            + '</g>')


def holiday(key, s=0.84, dx=0, dy=0, **p):
    p.setdefault('defs', HOLIDAY_DEFS)
    p['transform'] = hero(s, dx, dy)
    return 'nestiy-holiday-' + key, p


_RT = arm_tip('R', 150)
_LT = arm_tip('L', 150)

HOLIDAYS = dict([
    holiday('christmas', 0.8, -96, eyes='happy', mouth='smile', arms=(None, None),
            back=[xmas_tree(842, 930, 470)],
            front=[present(512, 784, 200, 140, CORAL, CREAM), hand(410, 800), hand(614, 800)],
            top=[present(696, 900, 116, 84, LAVENDER, AMBER, -4), sparkle(150, 220, 26), sparkle(560, 150, 20, AMBER), sparkle(90, 420, 16, CREAM)]),
    holiday('new-year', eyes='happy', mouth='grin', arms=(150, 150),
            back=[firework(170, 190, 120, CORAL), firework(860, 150, 100, LAVENDER), firework(120, 520, 64, MINT),
                  confetti_at([(320, 120, AMBER, 20), (690, 90, MINT, -30), (930, 420, CORAL, 40), (80, 760, LAVENDER, -20), (950, 700, AMBER, 15)])],
            front=[sparkler(_RT[0], _RT[1], _RT[0] + 70, _RT[1] - 190)]),
    holiday('lunar-new-year', eyes='happy', mouth='smile', arms=(None, None),
            back=[plum_branch(20, 160, 1.0), lantern(870, 200, 82, 70, RED, GOLD, 200)],
            front=[hongbao(512, 790, 140, 180, -4), hand(434, 812), hand(590, 800)],
            top=[coin(120, 900, 44), coin(190, 940, 40), coin(910, 930, 38)]),
    holiday('deepavali', mouth='smile', arms=(None, None),
            back=[rangoli(512, 926, 330)],
            front=[diya(496, 830, 196), hand(392, 826), hand(604, 836)],
            top=[diya(110, 900, 120), diya(900, 900, 120), sparkle(150, 300, 22, AMBER), sparkle(880, 260, 26, AMBER), sparkle(800, 120, 16, CREAM)]),
    holiday('eid', mouth='smile', arms=(None, None),
            back=[crescent(842, 190, 92), fanous(150, 300, 1.05), sparkle(700, 110, 20, AMBER), sparkle(960, 360, 16, CREAM), sparkle(330, 120, 18, CREAM)],
            front=[ketupat(500, 800, 80), hand(420, 806), hand(580, 806)]),
    holiday('vesak', mouth='smile', arms=(None, None),
            back=[paper_lantern(860, 230, 1.1, '#FFF0C9', 230), paper_lantern(160, 210, 0.8, '#FBE0EA', 210),
                  sparkle(330, 120, 18, CREAM), sparkle(690, 100, 16, AMBER)],
            front=[lotus(512, 790, 1.0), hand(400, 830), hand(624, 830)]),
    holiday('easter', 0.82, -40, eyes='happy', mouth='smile', arms=(None, None),
            front=[egg(512, 790, 70, 88, '#FFD66B', CORAL, 0, LAVENDER), hand(436, 816), hand(588, 816)],
            top=[basket(870, 880, 220), tulip(70, 980, 150, CORAL), tulip(140, 1000, 120, LAVENDER), blossom(200, 960, 26, '#FFFFFF'),
                 sparkle(160, 220, 22), sparkle(880, 260, 26, AMBER)]),
    holiday('good-friday', mouth='small', arms=(None, None), look=(0, 4),
            back=[sparkle(170, 260, 22, '#E6DDFB', 0.9), sparkle(860, 240, 26, '#E6DDFB', 0.9), sparkle(780, 120, 14, CREAM)],
            front=[lily_bouquet(512, 790), hand(470, 884), hand(554, 884)]),
    holiday('mid-autumn', eyes='happy', mouth='smile', arms=(130, None),
            back=[moon(790, 230, 170)],
            front=[lantern_on_stick(arm_tip('L', 130)[0], arm_tip('L', 130)[1], 110, 420, CORAL), mooncake(600, 790, 76), hand(676, 806)],
            top=[sparkle(560, 90, 18, CREAM), sparkle(960, 470, 16, CREAM)]),
    holiday('national-day', eyes='happy', mouth='grin', arms=(150, 150),
            back=[bunting(30, 60, 8), confetti_at([(160, 300, CORAL, 20), (900, 330, MINT, -25), (90, 560, AMBER, 40), (950, 620, LAVENDER, 10), (340, 230, MINT, -10)])],
            front=[pennant(_RT[0], _RT[1] + 10, 190, 140, 330)]),
    holiday('labour-day', eyes='happy', mouth='smile', arms=(18, 64),
            back=[sun(150, 170, 62)],
            front=[mug(arm_tip('R', 64)[0] + 54, arm_tip('R', 64)[1] - 20, 116), hand(*arm_tip('R', 64))],
            top=[toolbox(130, 900, 170), sparkle(880, 200, 20, AMBER)]),
    holiday('thanksgiving', eyes='happy', mouth='smile', arms=(None, None),
            front=[pie(512, 790, 140), hand(372, 808), hand(652, 808)],
            top=[leaf(150, 230, 42, '#E8893F', -30), leaf(880, 180, 38, '#E25F48', 25), leaf(90, 520, 32, GOLD, 50), leaf(950, 520, 34, '#E8893F', -40),
                 leaf(800, 70, 26, GOLD, 10), pumpkin(890, 920, 64), leaf(120, 930, 36, '#E25F48', 70)]),
    holiday('holi', eyes='happy', mouth='grin', arms=(150, 150),
            back=[puff(140, 230, 70, '#F27BAA'), puff(880, 200, 66, '#5FB3E8'), puff(90, 640, 54, '#F7CF4A'), puff(940, 640, 56, '#6CCB8E'), puff(512, 90, 44, '#A985E8')],
            front=[splash(170, 470, 24, '#F27BAA'), splash(232, 690, 18, '#F7CF4A'), splash(850, 470, 24, '#5FB3E8'), splash(800, 700, 18, '#6CCB8E'),
                   puff(_LT[0] - 20, _LT[1] - 30, 30, '#A985E8'), puff(_RT[0] + 20, _RT[1] - 30, 30, '#F27BAA')]),
    holiday('generic', eyes='happy', mouth='grin', arms=(150, 150),
            back=[confetti()],
            front=[popper(_RT[0] - 6, _RT[1], -62, 120)]),
])
POSES.update(HOLIDAYS)

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name, pose in POSES.items():
        with open(os.path.join(OUT, name + '.svg'), 'w') as f:
            f.write(svg(pose))
    print('wrote', len(POSES))
