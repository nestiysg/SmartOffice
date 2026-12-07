# Nestiy brand

## Character: Nestiy

All Nestiy products share one character, **Nestiy**: a glowing, egg-shaped peach body wearing a
matte salmon-coral house-roof hat with a blue chimney pipe, with dot eyes, a smile, rosy cheeks,
small arm nubs, stubby legs and iridescent butterfly wings on both sides. The official design is
`brand/nestiy-turnaround.jpg`.

**Never replace the official Nestiy logo** (the green house with the leaf) with the character.
App icons, splash screens, headers and other places for the logo keep the official logo as it is;
the character goes alongside it.

**Whenever you create or change graphics for any product** (icons, splash screens, illustrations,
empty states, onboarding, emails, marketing, store artwork), read `brand/NESTIY_CHARACTER.md` and
look at `brand/nestiy-turnaround.jpg` first, and use Nestiy as described there.

**The app is called My Office** (owner's request, Nov 2026) in everything people see. The iPhone bundle ID
is `com.nestiy.myoffice` (owner's request, Nov 2026); Android stays `com.nestiy.smartoffice` (published on
Google Play, which can't change it); the code name stays `smart_office`.

**The character is always called Nestiy** in everything people see (owner's request, Dec 2026): in the app,
its texts, store listing and screenshots. "Eggi", "Green" and "Fairy" are only names for the artwork files.

**My Office uses Eggi** (owner's choice, Nov 2026): the round white egg-shaped robot head with the black
screen face and cyan eyes (`brand/eggi/`, guide in `brand/eggi/README.md`), in the **Glass theme** (owner's
choice, Dec 2026; the benchmark is My Wallet's `docs/glass-theme/README.md` in `nestiysg/mywallet`):
`lib/app/theme.dart` (`Glass`: glass cards, inset, track, gloss and glow), `lib/widgets/glass.dart` (floating
frosted tab bar, choice bar, progress bar) and the calm page with faint mint glows (`FairyBackdrop`). Tiles are
one plain colour with the thickness in `GlassRim` (no layout room) and no shadows; only the selected green keeps its
glow. Each day's events sit in one glass card. Draw glass on a Container or DecoratedBox, never an `Ink`; sheets and
dialogs stay solid. The app's `assets/nestiy/<pose>.webp` and `assets/nestiy/holidays/*.webp` are copies of
`brand/eggi/webp/eggi-<pose>.webp` (holidays: eid = hari-raya, generic = celebrate, lunar-new-year =
chinese-new-year, national-day = flag); store artwork uses `brand/eggi/png/`. The Green and Fairy files
stay for other teams. Don't redraw a character by hand: new poses come from the website's `brand/eggi/`.

**Nestiy Record listens on the phone** (owner's choice, Nov 2026): speech to text, voice detection and voice
matching use sherpa-onnx with models downloaded once from the sherpa-onnx releases
(`lib/record/record_models.dart`) for the live text and "Who is talking?". With **Improve accuracy with AI**
on (default, owner's choice B, Nov 2026), the recording (FLAC, `lib/record/flac_encoder.dart`) goes to the
website when recording stops, where Gemini 2.5 Flash-Lite transcribes it with the names given
(`minutes.php?action=audio_part` / `transcribe`); nothing is kept. Then the website's AI writes the minutes,
decisions and action items (`summarise`). The meeting language is asked once in the first "Who is talking?"
box (English by default). Nothing goes to the AI before the one-time "Write the minutes with AI?" permission box, which names the provider (`AppConfig.aiProvider`, guideline 5.1.2(i)). Before the minutes are written, the conversation can be corrected (`lib/record/transcript_review_page.dart`). Without these (guest, switch off, older website, error) the phone's transcript is used.
Nestiy Record also carries on minutes written by hand (mic button in the editor and in Take minutes).
Before **every** recording the person confirms "Recording is allowed in this room" and "Everyone here knows and
agrees to be recorded" (`askRecordingAllowed`, owner's request, Dec 2026); the start screen shows a privacy note.

**Firebase Analytics on iPhone only** (owner's decision, Dec 2026), only so Google Ads can count installs
(`first_open`): the `FirebaseAnalytics` Swift package (Firebase 12.x, pinned below 13 because Google Sign-In needs App Check 11; no advertising ID; never add
`FirebaseAnalyticsIdentitySupport`, AdSupport or the tracking prompt), started in `ios/Runner/AppDelegate.swift`
only when `ios/Runner/GoogleService-Info.plist` exists. Ad personalisation and automatic screen reports are off
(Info.plist). No other Firebase parts, no Dart Firebase plugins, nothing on Android.

**Exception, My Office app icon (owner's request, Oct 2026):** the My Office launcher icon is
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

My Office is the **free companion of nestiy.com**. No in-app purchases, and nothing in the app, its
screenshots or its App Store listing mentions Pro, plans, prices, memberships, upgrades or buying, or
links to buy on nestiy.com. Account limits show only as the neutral notice in
`lib/widgets/limit_notice.dart`, never the server's message. Its one extra line, "Manage your account at
nestiy.com" (owner's decision, Dec 2026, the same in every Nestiy app), is plain text: never a link or a
button. Keep `expectNoSalesWords` in
`test/screens_test.dart` passing. The app is iPhone only.
