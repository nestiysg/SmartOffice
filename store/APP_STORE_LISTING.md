# Smart Office by Nestiy: App Store listing

Paste these into App Store Connect, on the "1.0 Prepare for Submission" page and on App Information.

## App Information

- **Name** (30 max): `Smart Office by Nestiy`
- **Subtitle** (30 max): `Notes, minutes and calendar`
- **Category:** Productivity (secondary: Business)

## Promotional text (170 max)

Take meeting minutes step by step, email them in one tap, and let Nestiy plan your tasks. Notes, floor plans and a calendar too, all synced with nestiy.com.

## Keywords (100 max, comma separated, no spaces)

meeting,minutes,notes,calendar,planner,agenda,tasks,floor plan,measure,office,AI,assistant,holidays

## Description (4000 max)

Smart Office keeps your whole office in one place: notes, designs, meeting minutes and calendars, with Nestiy, your friendly helper, by your side.

MEETING MINUTES, STEP BY STEP
• Pick a template and Nestiy walks you through it: details, attendees, agenda, discussion, decisions and action items
• Choose owners straight from the attendee list
• Continue from an earlier meeting, so nothing gets lost between weeks
• Email the minutes as a PDF to everyone in one tap
• Send each owner a calendar reminder for their action item, and your own tasks go straight into your calendar

ASK NESTIY
• Stuck on an action item? Ask Nestiy for a step-by-step plan, a checklist, an email draft or research on options and prices
• Nestiy's report is saved with your minutes and emailed to you

NOTES THAT FEEL LIKE PAPER
• Type on ruled lines, or write and draw with the pen
• Coloured pens, highlighter, eraser and shapes
• Bullet and numbered lists (1., a., i., A., I.) and tables
• Add photos, then move and resize them

DESIGNS AND FLOOR PLANS
• Draw rooms and layouts on a grid
• Measure lengths and areas to scale (1:50, 1:100 and more)
• Add a calculation box to work out costs, for example carpet × price per m²

CALENDAR
• Public holidays for your country, with a festive Nestiy for each one
• Add, change and delete events, and invite guests by email
• Send events automatically to your Google, Outlook or iCloud calendar

ONE ACCOUNT, EVERYWHERE
• Sign in with Apple, Google or email
• Everything syncs with nestiy.com, so you can carry on at your desk
• Light and dark themes
• Try it without an account first

FREE TO START
The free plan includes 2 notes, 2 designs, 2 meeting minutes, 1 calendar and 10 MB of storage.

Questions or ideas? Write to hello@nestiy.com. We'd love to hear from you.

## URLs

- **Support URL:** https://www.nestiy.com
- **Marketing URL** (optional): https://www.nestiy.com
- **Privacy Policy URL:** https://www.nestiy.com/privacy-policy.html
- **Copyright:** 2026 Nestiy

## What's New (only from version 1.0.1)

Leave it empty for the first version.

## Screenshots

Upload these in order, 01 to 09:

| Tab in App Store Connect | Folder | Size | |
| --- | --- | --- | --- |
| iPhone with Dynamic Island (medium display) | `store/appstore/iphone/` | 1206 × 2622 | required |
| iPad 13" display | `store/appstore/ipad/` | 2064 × 2752 | required (the app runs on iPad) |
| iPhone with Dynamic Island (large display) | `store/appstore/iphone-large/` | 1320 × 2868 | optional |
| iPhone Duo | — | — | optional (required from April 2027 with the iOS 27.1 SDK) |
| Apple Watch | — | — | not needed (no Watch app) |

App Store Connect scales screenshots down for smaller iPhones. Product Page Information → Header and Search Results (`python3 store/creative.py` makes them):

| Tab | File | Size |
| --- | --- | --- |
| Header | `store/appstore/creative/header.png` | 3840 × 1646 (21:9) |
| Search Results | `store/appstore/creative/search-results.png` | 3840 × 2560 (3:2) |

Both are optional. Without them the App Store shows the screenshots. `store/raw/` has the same screens without captions.

To make them again after the app changes:

```bash
flutter test test/store_screenshots_test.dart --update-goldens --dart-define=STORE_SHOTS=../store/raw
python3 store/frame.py
```

## App Review notes (App Review Information → Notes)

Smart Office is the mobile app for nestiy.com, and accounts are shared with the website.
The demo account above is on the free plan (so Account → Go Pro is shown) and has sample data. You can also tap "Try it without an account" to use the app as a guest (guest data is kept only until the app closes).
Sign in with Apple and Google are on the sign-in page. To delete an account: Account → Delete account.
"Ask Nestiy" is an AI assistant that helps with action items in the user's own meeting minutes. Before anything is sent to the AI provider (Anthropic), the app explains what is shared and asks for permission (guideline 5.1.2(i)). "Email the minutes" and calendar invitations send emails from our server only to addresses the user enters.
Pro is sold with In-App Purchase (non-renewing, 1 or 12 months) on Account → Go Pro, or when a free-plan limit is reached. A Pro plan bought on nestiy.com also works in the app (same account), as guideline 3.1.3(b) allows; the same plans are on sale in the app with In-App Purchase. There are no links or buttons to buy elsewhere.
