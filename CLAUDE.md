# Nestiy brand

## Character: Nestiy

All Nestiy products share one character, **Nestiy**: a glowing, egg-shaped peach body wearing a
matte salmon-coral house-roof hat with a blue chimney pipe, with dot eyes, a smile, rosy cheeks,
small arm nubs, stubby legs and iridescent butterfly wings on both sides. The official design is
`brand/nestiy-turnaround.jpg`.

> **Green (November 2026):** Nestiy also has a character called **Green**, a glossy 3D white house robot with a green roof, a black screen face and glowing cyan eyes (`brand/green/`, see its README). Fairy and Green (and White, where added) all stay. Each product team chooses which one to use for future deployments; until this product's team decides, keep using the character it already shows. Never delete any character's files.

**Never replace the official Nestiy logo** (the green house with the leaf) with the character.
App icons, splash screens, headers and other places for the logo keep the official logo as it is;
the character goes alongside it.

**Whenever you create or change graphics for any product** (icons, splash screens, illustrations,
empty states, onboarding, emails, marketing, store artwork), read `brand/NESTIY_CHARACTER.md` and
look at `brand/nestiy-turnaround.jpg` first, and use Nestiy as described there.

For the AI assistant and any new artwork, use the official 3D poses in `brand/nestiy/3d/`
(transparent renders). New poses are made with a 3D image AI from the master front view
`brand/nestiy/3d/nestiy-front.png`, as described in `brand/NESTIY_CHARACTER.md`, so Nestiy stays
on-model; don't redraw the character by hand.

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
