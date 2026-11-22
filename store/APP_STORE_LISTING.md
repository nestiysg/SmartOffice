# My Office by Nestiy: App Store listing

Paste these into App Store Connect, on the "1.0 Prepare for Submission" page and on App Information.

The app is the **free companion of nestiy.com** (guideline 3.1.3(f), "Free stand-alone apps"): nothing
here, in the app or in the screenshots mentions Pro, plans, prices, memberships, upgrades or buying, and
there are no in-app purchases. Keep it that way.

## App Information

- **Name** (30 max): `My Office by Nestiy`
- **Subtitle** (30 max): `Notes, minutes and calendar`
- **Category:** Productivity (secondary: Business)

## Promotional text (170 max)

The free mobile companion of nestiy.com's Smart Workplace. Take meeting minutes step by step, email them in one tap, and ask Nestiy for next steps.

## Keywords (100 max, comma separated, no spaces)

meeting,minutes,notes,calendar,agenda,tasks,layout,measure,office,AI,assistant,holidays,workplace

## Description (4000 max)

My Office is the free mobile companion of nestiy.com's Smart Workplace: the same Nestiy account, the same notes, designs and meeting minutes, now on your iPhone. Nestiy, your friendly helper, is by your side.

NESTIY RECORD
• Put your iPhone on the table and Nestiy listens to the meeting
• Nestiy tells the voices apart and asks "Who is talking?" when someone new speaks
• Professional minutes are written for you: a summary, who raised what and who agreed, decisions and action items
• Already taking minutes? Tap the mic and Nestiy carries on the same meeting
• Meetings in English, Malay, Chinese, Tamil and many more languages
• Accurate transcripts with AI, or keep everything on your iPhone: your choice

MEETING MINUTES, STEP BY STEP
• Pick a template and Nestiy walks you through it: details, attendees, agenda, discussion, decisions and action items
• Choose owners straight from the attendee list
• Continue from an earlier meeting, so nothing gets lost between weeks
• Email the minutes as a PDF to everyone in one tap
• Send each owner a calendar reminder for their action item, and your own tasks go straight into your calendar

ASK NESTIY
• Stuck on an action item? Ask Nestiy for next steps, a checklist, an email draft or research on the options
• Nestiy's report is saved with your minutes and emailed to you

NOTES THAT FEEL LIKE PAPER
• Type on ruled lines, or write and draw with the pen
• Coloured pens, highlighter, eraser and shapes
• Bullet and numbered lists (1., a., i., A., I.) and tables
• Add photos, then move and resize them
• Add an empty line anywhere: the lines below move down, onto a new page if needed
• Copy a whole note in one go

DESIGNS AND LAYOUTS
• Draw rooms and layouts on a grid
• Measure lengths and areas to scale (1:50, 1:100 and more)
• Add a calculation box, for example to work out how much carpet a room needs

CALENDAR
• Public holidays for your country, with a festive Nestiy for each one
• Today first, then your week, then what's coming up day by day
• Add, change and delete events, and invite guests by email
• Mark events completed, cancelled or rescheduled, with notes and files for every date
• Send events automatically to your Google, Outlook or iCloud calendar

ONE ACCOUNT, EVERYWHERE
• Sign in with Apple, Google or email, or create a Nestiy account in the app
• Everything syncs with nestiy.com, so you can carry on at your desk
• Light and dark themes
• Try it without an account first

Questions or ideas? Write to hello@nestiy.com. We'd love to hear from you.

## URLs

- **Support URL:** https://www.nestiy.com/#contact
- **Marketing URL** (optional): https://www.nestiy.com
- **Privacy Policy URL:** https://www.nestiy.com/privacy-policy.html
- **Copyright:** 2026 Nestiy

## What's New (only from version 1.0.1)

Leave it empty for the first version.

## Screenshots

The app is **iPhone only**, so App Store Connect asks for no iPad screenshots. Upload these in order, 01 to 09:

| Tab in App Store Connect | Folder | Size | |
| --- | --- | --- | --- |
| iPhone with Dynamic Island (medium display) | `store/appstore/iphone/` | 1206 × 2622 | required |
| iPhone with Dynamic Island (large display) | `store/appstore/iphone-large/` | 1320 × 2868 | optional |

If App Store Connect still shows iPad screenshots from an earlier version, delete them.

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

Use a **normal account** with sample data as the demo account (not an admin account).

> My Office is the free mobile companion of nestiy.com's Smart Workplace; accounts are shared with the website. The demo account above has sample data. You can also tap "Try it without an account" to use the app as a guest (guest data is kept only until the app closes).
> Sign in with Apple and Google are on the sign-in page. To delete an account: Account → Delete account.
> "Ask Nestiy" is an AI assistant that helps with action items in the user's own meeting minutes. Before anything is sent to the AI provider (Anthropic), the app explains what is shared and asks for permission (guideline 5.1.2(i)). "Email the minutes" and calendar invitations send emails from our server only to addresses the user enters.
> Account limits: the app contains no in-app purchases and no prices, plans, memberships, or links or calls to action to buy anything (guideline 3.1.3(f)). Nestiy accounts have usage limits (by default 2 notes, 2 designs, 2 meeting minutes, 1 calendar and 10 MB of storage), which the website sets for each account. When one is reached, the app only shows a notice saying which limit was reached.

## App Store Connect checklist

- **Build:** the new build (iPhone only, no in-app purchases).
- **In-App Purchases and Subscriptions** on the version page: add **none**. Leave
  `com.nestiy.smartoffice.pro.1month` / `.pro.12months` unsubmitted, or remove them.
- **App Privacy:** remove "Purchases" (Purchase History) and "Payment Info" if they were added.
- **App Privacy:** with "Improve accuracy with AI" on (the default), Nestiy Record sends the meeting recording and its written conversation to nestiy.com to transcribe and summarise; neither is stored. Declare **Audio Data** and **Other User Content**, used for App Functionality, linked to the user, not used for tracking. Say so in the review notes too.
  The rest stays: contact info (name, email) and user content (notes, designs, minutes, photos),
  linked to the user, for app functionality, not used for tracking.
- Delete the iPad screenshots and the in-app purchase review screenshots.
- **Version Release:** "Manually release this version".
- If a version with in-app purchases is waiting for review, remove it from review and submit the new build instead.
- Reply to the earlier 3.1.1 message in App Review: "The app no longer sells anything. It is now the
  free companion of nestiy.com (guideline 3.1.3(f)): no in-app purchases, and no prices, plans or
  links to buy. Account limits show only as a neutral notice."
