# Nestiy brand

## Character: Nestiy

All Nestiy products share one character, **Nestiy**: a glowing, egg-shaped peach body wearing a
matte salmon-coral house-roof hat with a blue chimney pipe, with dot eyes, a smile, rosy cheeks,
small arm nubs, stubby legs and iridescent butterfly wings on both sides. The official design is
`brand/nestiy-turnaround.jpg`.

**Never replace the official Nestiy logo** (the green house with the leaf) with the character.
App icons, splash screens, headers and other places for the logo keep the official logo as it is;
the character goes alongside it.

> **Eggi (November 2026):** Nestiy also has a character called **Eggi**, an egg-shaped white robot head with a black screen face and glowing cyan eyes (`brand/eggi/`, see its README). It is stored here for later: don't use it in this product until the owner asks for it, and keep showing the character the product already uses. Never delete any character's files.

**Whenever you create or change graphics for any product** (icons, splash screens, illustrations,
empty states, onboarding, emails, marketing, store artwork), read `brand/NESTIY_CHARACTER.md` and
look at `brand/nestiy-turnaround.jpg` first, and use Nestiy as described there.

**Smart Office uses Green** (owner's choice, Nov 2026): the glossy white house robot with the green
roof (`brand/green/`, guide in `brand/green/README.md`), in the My Wallet look (`lib/app/theme.dart`:
Manrope, Nestiy green, white bordered cards on a flat near-white page, green-grey dark theme). The app's
`assets/nestiy/<pose>.webp` and `assets/nestiy/holidays/*.webp` are copies of `brand/green/webp/`
(same pose names); store artwork uses `brand/green/png/`. The Fairy files (`brand/nestiy/3d/`) stay
for other teams. Don't redraw a character by hand: new Green poses come from `brand/green/png/green-front.png`.

**Exception, Smart Office app icon (owner's request, Oct 2026):** the Smart Office launcher icon is
the owner's own artwork (a checklist and a light bulb on a soft blue-to-pink square,
`assets/icon/source/app_icon_original.jpg`), not the official logo. The splash screen and in-app
logo places still use the official logo.

# TestFlight uploads: ask the owner first

`.github/workflows/ios-testflight.yml` builds the app and uploads it to TestFlight on **every push to
`main` or `claude/smart-office-updates`** (see `docs/testflight-upload.md`). **Never trigger an upload
without the owner's permission in the conversation:**

- Put `[skip ci]` in the message of every commit you push, and in the merge commit title when you
  merge a pull request, unless the owner has said yes to a TestFlight build from it.
- Before pushing or merging, ask: "Do you want a TestFlight build from this?" Only a clear yes for
  that change counts; a yes for an earlier build doesn't carry over.
- Don't press "Run workflow" or re-run TestFlight jobs without the owner's yes either.

# Nothing is sold in the app (App Store guideline 3.1.3(f))

Smart Office is the **free companion of nestiy.com**. No in-app purchases, and nothing in the app, its
screenshots or its App Store listing mentions Pro, plans, prices, memberships, upgrades or buying, or
links to buy on nestiy.com. Account limits show only as the neutral notice in
`lib/widgets/limit_notice.dart`, never the server's message. Keep `expectNoSalesWords` in
`test/screens_test.dart` passing. The app is iPhone only.
