# Nestiy, our character

![Nestiy](nestiy-character.png)

**Nestiy** is the character for **every Nestiy product**: the Nestiy app, Smart Office, the
website, Smart Break / Smart Holiday, marketing, and anything new. Any graphic made for a
product (app icons, splash screens, empty states, onboarding, error and success screens, emails,
social posts, store screenshots, website illustrations, loading animations) should feature or
follow Nestiy.

> **Green (November 2026):** Nestiy also has a character called **Green**, a glossy 3D white house robot with a green roof, a black screen face and glowing cyan eyes (`brand/green/`, see its README). Fairy and Green (and White, where added) all stay. Each product team chooses which one to use for future deployments; until this product's team decides, keep using the character it already shows. Never delete any character's files.

## What Nestiy looks like

**The official design is `nestiy-turnaround.jpg`** (front, 3/4, side and back views). When in
doubt, match that picture exactly. Keep these the same in every picture:

- **Body:** a plump, egg-shaped peach body, roundest in its lower half, that **glows softly from
  inside** like a lantern (warm cream in the middle, peach at the edges).
- **Roof hat:** a soft, salmon-coral cone **house roof** with a rounded tip and a thick rounded brim,
  a little wider than the body. It is **matte with a gentle glow**: no shine or gloss highlights.
  It is the "nest" (home) in the name.
- **Chimney:** a short **blue chimney pipe** with a wider cap and an open top. It sits on the left
  slope of the roof in the front view, and on the right in the back view.
- **Face:** two dark-brown oval eyes with a tiny highlight, a small happy smile, and rosy cheeks.
  The face sits in the middle of the body. No nose.
- **Arms and legs:** small tapered arm nubs at the sides of the body, and two short stubby legs.
- **Wings:** iridescent, glassy **butterfly wings on both sides of the back**: a big upper wing
  and a smaller lower wing on each side, blue at the edges fading to lavender and pink, with a
  thin inner outline. Nestiy floats or hovers.
- **Style:** soft 3D "clay toy" look with rounded shapes and gentle lighting. Cute, calm and
  friendly; never sharp, scary or sarcastic.

## Colours

| Part | Colour |
| --- | --- |
| Body | `#FDECD2` centre → `#F8C9A8` → `#EFB494` edges |
| Roof | `#F29E94` → `#E9877D` (matte), brim `#D96F68` |
| Chimney | `#4C9DBF` blue, shade `#2F7395`, opening `#1F4F68` |
| Wings | `#BFE0F6` blue → `#C8BDF2` lavender → `#F2C9E4` pink, edge `#A9CBEB`, about 60–75% opacity |
| Eyes | `#5A3328` dark brown |
| Cheeks | `#E3998A` rose |
| Glow | warm cream `#FFF1DE` |

Nestiy works on soft blue skies (the turnaround's background) and on dark night backgrounds,
where the glow stands out, as well as on the product colours.

## How to use Nestiy

- Use the name **Nestiy** for the character in text, for example "Nestiy is saving your note…".
- **Matching each product:** Nestiy can hold or use a prop for the product: a notebook or pen for
  Smart Office, a suitcase or map for Smart Holiday, a shopping basket for groceries, coins for
  finance. Keep the body, roof, chimney, face and wings unchanged.
- **Moods:** happy (default), waving hello, thinking (for loading), sleepy (for empty states),
  cheering (for success), and gently worried with a small sweat drop (for errors). Never angry.
- **The official Nestiy logo stays.** The logo (the green house with the leaf: `assets/logo*.png`
  in the Nestiy app, `assets/img/nestiy-logo.svg` on the website) is the brand mark. Use it,
  unchanged, wherever the logo belongs: app icons, splash screens, the website header and favicon,
  sign-in screens, store listings. **Never replace the logo with the character.** Nestiy the
  character appears *alongside* it, as the assistant, mascot and illustrations.
- Don't stretch it, recolour the roof or body, add a mouth with teeth, remove the wings or
  chimney, or draw it in a flat or sharp-cornered style.

## Nestiy as the personal AI assistant

Nestiy is the face of the **AI assistant features** in every product: each person's own helper.
Use these poses for the assistant's states (the official 3D renders in `brand/nestiy/3d/`;
the 3/4, side, back and listening poses are still the vector ones in `brand/nestiy/png/`):

| Pose | File | Use it when |
| --- | --- | --- |
| Front | `nestiy-front` | The assistant's avatar, chat header, profile picture |
| 3/4, side, back | `nestiy-three-quarter`, `nestiy-side`, `nestiy-back` | Official turnaround views; placing Nestiy beside content |
| Hello | `nestiy-hello` | Opening the assistant, first-time welcome, onboarding |
| Listening | `nestiy-listening` | The person is typing or speaking a request |
| Thinking | `nestiy-thinking` | Working on an answer (loading) |
| Talking | `nestiy-talking` | Showing an answer or a message from Nestiy |
| Idea | `nestiy-idea` | Tips, suggestions, "did you know" |
| Working | `nestiy-working` | Writing notes, minutes, summaries (Smart Office) |
| Celebrate | `nestiy-celebrate` | Done, saved, goal reached |
| Oops | `nestiy-oops` | Errors, no connection, limit reached (gently worried, never angry) |
| Sleeping | `nestiy-sleeping` | Empty states, nothing here yet, quiet hours |
| Pointing | `nestiy-pointing` | Highlighting a button or feature in a tour |
| Wink | `nestiy-wink` | Friendly confirmations, small wins |
| Flying | `nestiy-flying` | Moving between screens, "on my way", sync in progress |

Character sheet: `brand/nestiy/nestiy-character-sheet.png`.

## Source files

- `nestiy/3d/*.png`: **the official 3D Nestiy** (Oct 2026): transparent 1024 × 1024 renders of the
  12 assistant poses and the 14 holiday poses, made with a 3D image AI from one master front view
  (`nestiy-front.png`). New poses: give the AI that front view as the reference, start the prompt
  with "Keep the character exactly as in the reference image: same egg-shaped body with no neck or
  torso, same roof hat and blue chimney, both butterfly wings always visible, same colours. Only
  change the pose and the props.", ask for a transparent PNG, and check it matches before use.
  Smart Office uses 640 px WebP copies in `assets/nestiy/`.
- `nestiy-turnaround.jpg`: the original design (front, 3/4, side, back).
- `nestiy-character.png`: an earlier concept picture, kept for history; follow the turnaround.
- `nestiy/svg/*.svg`: the earlier vector character, redrawn from the turnaround; use it where a
  vector is needed (it is the flat stand-in for the 3D Nestiy).
- `nestiy/png/*.png`: transparent 2048 × 2048 renders of every pose (1024 px in the website and
  marketing repos).
- `nestiy/gen.py`: builds all poses from the same parts (body, roof, chimney, face, arms, wings,
  props), so every pose stays on-model. To add a pose, add an entry to `POSES`, then run
  `python3 gen.py && node render.js 2048`. The renderer needs Node and Playwright with Chromium.

## Holiday poses

For public holidays in calendars (Smart Office), Nestiy dresses for the day. The official ones are
the 3D renders `3d/nestiy-holiday-<key>.png` (the older vector ones are `svg/` and `png/`); the app
uses 640 px copies in `assets/nestiy/holidays/<key>.webp`.

| Key | Nestiy with |
| --- | --- |
| `christmas` | a wrapped present, beside a small decorated tree with another present |
| `new-year` | a sparkler, fireworks and confetti |
| `lunar-new-year` | a red envelope, a red lantern, gold coins and plum blossom |
| `deepavali` | a glowing diya, with lamps and rangoli petals |
| `eid` | a ketupat, a hanging lantern and a crescent moon |
| `vesak` | a lotus and soft paper lanterns |
| `easter` | a painted egg, a basket of eggs and spring flowers |
| `good-friday` | white lilies (calm) |
| `mid-autumn` | a mooncake, a paper lantern and the full moon |
| `national-day` | a coral pennant with a white star (no country's flag) and bunting |
| `labour-day` | a cup of tea on a day off, a small toolbox, sunshine |
| `thanksgiving` | a pie, a pumpkin and autumn leaves |
| `holi` | colour powder puffs |
| `generic` | a party popper and confetti (any other holiday) |

Props are cultural and festive, never religious figures. Holidays are matched to a key by name
(`lib/office/holiday_themes.dart` in Smart Office).
