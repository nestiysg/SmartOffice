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
            f'{DEFS}{"".join(p.get("back", []))}{char}{"".join(p.get("top", []))}</svg>')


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

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name, pose in POSES.items():
        with open(os.path.join(OUT, name + '.svg'), 'w') as f:
            f.write(svg(pose))
    print('wrote', len(POSES))
