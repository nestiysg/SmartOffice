# Eggi, a Nestiy character

![Eggi poses](eggi-sheet.png)

**Eggi** is one of the Nestiy characters. It is kept here, ready to use, but **no app or website
uses it yet**: the owner tells each team when its product should start using Eggi. Until then, keep
showing the character the product already uses, and don't delete or replace any character's files.

| Character | What it is | Where its files are |
| --- | --- | --- |
| **Fairy** | The original Nestiy: the glowing peach fairy with the coral house-roof hat, blue chimney and butterfly wings. | `brand/NESTIY_CHARACTER.md`, `brand/nestiy/` |
| **White** | A flat 2D white house with a black outline, a black screen face and glowing cyan eyes. | `brand/white/` (where added) |
| **Green** | A glossy 3D white house robot with a green roof, a black screen face and glowing cyan eyes. | `brand/green/` (where added) |
| **Eggi** | A round, egg-shaped white robot head with a big black screen face and glowing cyan eyes, drawn as a cartoon sticker. | this folder |

## What Eggi looks like

- **Head:** a smooth, rounded egg shape in glossy white with soft lavender shading and a thin dark
  outline, like a sticker. No roof, no arms or legs.
- **Face:** a large glossy black screen. The eyes and mouth glow cyan, with small cyan dashes as
  cheeks.
- **Accessories:** mood poses add a small sign beside Eggi (a speech bubble, light bulb, gear, "Zzz",
  "!!"); festival looks add a hat, props and a title banner. The head and face stay the same.
- **Style:** bright, clean cartoon sticker art; cute, calm and friendly.

## Colours

| Part | Colour |
| --- | --- |
| Head | glossy white with lavender shading, about `#E6E8F8` |
| Outline | dark navy, about `#141A3A` |
| Screen | glossy black |
| Eyes, mouth, cheeks | glowing cyan, about `#2EE6F0` |

## Poses

All files are named `eggi-<pose>`. Where Fairy and Green have the same pose, the name is the same,
so a product can switch characters pose for pose.

- **Views:** `front`, `front-flat` (a flatter 2D version), `three-quarter`, `side`, `back`.
- **Assistant and moods:** `hello`, `talking`, `thinking`, `idea`, `working`, `pointing`, `wink`,
  `flying`, `celebrate`, `oops`, `sleeping`.
- **Festivals:** `chinese-new-year`, `new-year`, `christmas`, `easter`, `good-friday`, `vesak`,
  `hari-raya` (says "Eid"), `deepavali`, `mid-autumn`, `holi`, `thanksgiving`, `labour-day`,
  `flag` (says "National Day"). Most festival looks include English title text.

Suggested uses: `hello` to greet, `thinking` while loading, `sleeping` for empty states,
`celebrate` for success, `oops` for errors.

## Files

- `png/` — the full-size images, 1254 × 1254, transparent. These are the masters.
- `webp/` — 512 × 512 transparent copies, ready for apps and the website.
- `eggi-sheet.png` — every pose on one page.

## Using Eggi in a product (when the owner asks)

- **Flutter apps:** copy the WebPs you need into the app's `assets/` and register them in
  `pubspec.yaml`, then show them where the current character is shown.
- **Website:** copy the WebPs to `assets/img/eggi/`.

## Rules

- **The official Nestiy logo stays.** Never replace the logo (the green house with the leaf) with
  Eggi. Eggi appears *alongside* the logo.
- Don't stretch Eggi, recolour it, add a roof, or redraw it by hand. New poses should be made from
  `png/eggi-front.png` so Eggi stays on-model.
