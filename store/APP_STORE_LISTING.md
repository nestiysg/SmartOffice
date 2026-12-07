# My Office by Nestiy: App Store submission guide

Everything to check, paste or choose in App Store Connect (https://appstoreconnect.apple.com), in
order. Bundle ID **`com.nestiy.myoffice`** (a new App Store Connect app; see step 0), version 1.0.0, **iPhone only**. Use the **next TestFlight
build (116 or later)**: it has the My Office name everywhere and the AI permission boxes App Review
looks for.

## The story for App Review

My Office is the **free mobile companion of My Office on nestiy.com**: the same notes, designs,
meeting minutes and calendars as the website, with the same Nestiy account. It has **no in-app
purchases**. It never shows prices, plans, memberships or anything to buy, and it never points
anywhere to buy. When an account reaches one of its limits, the app only says which limit was reached.

This fits Apple guideline **3.1.3(f), "Free stand-alone apps"**: a free app that goes with a paid web
service needs no in-app purchase, as long as there's no purchasing inside the app and no call to
action to buy outside it. Keep it that way in every update: no prices, plans, memberships, Pro,
"upgrade" or links to buy in the app, its screenshots or its App Store text.

The AI features (Nestiy Record's minutes and Ask Nestiy) **ask permission first and name the AI
provider** (guideline 5.1.2(i)); nothing goes to the AI without that "Allow".

## Files you upload (folder `store/`)

| What | File(s) | Size |
| --- | --- | --- |
| Screenshots, iPhone 6.9" (required) | `store/appstore/iphone-large/01-home.png` … `09-dark.png` | 1320 × 2868 |
| Screenshots, iPhone 6.3" (optional) | `store/appstore/iphone/01-home.png` … `09-dark.png` | 1206 × 2622 |
| Featuring artwork, Header | `store/featuring/header-5244x2950.png` | 5244 × 2950 |
| Featuring artwork, Search Results | `store/featuring/search-results-3840x1646.png` | 3840 × 1646 |
| App icon (only if a form asks; normally it comes from the build) | `store/appstore/app-icon-1024.png` | 1024 × 1024 |

No iPad screenshots: the app is iPhone-only. No review screenshots: there are no in-app purchases.

---

## Step 0. Before you start (checklist)

**New bundle ID `com.nestiy.myoffice` (one-time setup, before the first build):**
- [ ] **App ID:** developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → **+** →
      App IDs → App → Bundle ID (Explicit) `com.nestiy.myoffice`, description "My Office", and tick
      **Sign in with Apple** (Enable as a primary App ID). Register.
- [ ] **Provisioning profile:** Profiles → **+** → **App Store Connect** → App ID `com.nestiy.myoffice` →
      the same Apple Distribution certificate → name it "My Office App Store" → Download. Then GitHub →
      nestiysg/SmartOffice → Settings → Secrets → Actions → **APPLE_PROVISIONING_PROFILE_BASE64** → Update
      with `base64 -i My_Office_App_Store.mobileprovision | pbcopy`. (The build stops with a clear message
      if the old profile is still there.)
- [ ] **App Store Connect app:** Apps → **+** → New App → iOS, name `My Office by Nestiy`, language
      English, Bundle ID `com.nestiy.myoffice`, SKU `myoffice`. App names are unique: if the old
      `com.nestiy.smartoffice` app already uses that name, rename the old one first (e.g. "Smart Office
      (old)") or remove it if it was never released.
- [ ] **Sign in with Apple on the website:** `com.nestiy.myoffice` added to `apple_client_ids` in the live
      `api/config.php` (keep the old one there too).
- [ ] **Google sign-in on iPhone:** Google Cloud Console → APIs & Services → Credentials → the **iOS**
      OAuth client used by the app (`599386397163-kppp3ba…`) → change its **Bundle ID** to
      `com.nestiy.myoffice` → Save. (Same client ID, so nothing changes in the app.)

- [ ] **Website v109 is live on nestiy.com** (it includes v105–v108). Check:
      - https://www.nestiy.com/privacy-policy.html: section 14 is "My Office (website)" and section 19
        is Nestiy Record (audio stays on the phone unless "Improve accuracy with AI" is on; then the
        recording goes to nestiy.com and Google Gemini and isn't kept).
      - Admin → System check: Minutes AI and transcripts both say **Gemini** and the test minutes work.
- [ ] **Live `api/config.php`:** `com.nestiy.myoffice` is in `apple_client_ids` (Sign in with Apple).
- [ ] **On the TestFlight build, sign in all three ways:** Sign in with Apple, Google and email.
      Sign in with Apple failing is the most common rejection.
- [ ] **Try Nestiy Record once on the build:** download, record a minute with a colleague, Allow the
      AI, check the conversation, Write the minutes. Also try the mic button in existing minutes.
- [ ] **Demo account for App Review:** a normal nestiy.com account you keep (not an admin), e.g.
      `appreview@nestiy.com`, with a strong password. Give it one Office with 2 notes, 1 design,
      2 meeting minutes (with action items and owners) and a calendar with a few events. Sign in to it
      once on the build to check.
- [ ] **Links in the app open** (Me tab): Privacy Policy, Contact support (Mail).
- [ ] **https://www.nestiy.com/#contact** shows the contact form and email (it's the Support URL).
- [ ] **No subscriptions or in-app purchases for My Office:** leave the old
      `com.nestiy.smartoffice.pro.1month` / `.pro.12months` unsubmitted (or remove them) and don't add
      them to the version. Delete any old in-app purchase review screenshots and iPad screenshots.
- [ ] **Agreements:** App Store Connect → Business → Agreements. Nothing should be "Pending".

---

## Step 1. App Information (left menu → General → App Information)

| Field | Value |
| --- | --- |
| Name (30 max) | `My Office by Nestiy` |
| Subtitle (30 max) | `Meeting minutes, notes & AI` |
| Primary category | Productivity |
| Secondary category | Business |
| Content rights | "No, it does not contain, show, or access third-party content" |
| Age rating | 4+ (step 4) |

No App Store Server Notifications needed (nothing is sold in the app).

---

## Step 2. Pricing and Availability (left menu → Monetization → Pricing and Availability)

- Price: **Free** (USD 0). No in-app purchases.
- Availability: all countries and regions **except China mainland** (Hong Kong, Macao and Taiwan can
  stay). The app writes AI content (Nestiy Record's minutes, Ask Nestiy), which in China mainland needs a
  filing with the Cyberspace Administration of China, and Google Gemini isn't available there.
- **AI Generated or Synthetic Content** box ("Does your app offer AIGC services in China mainland?"):
  **No** (true once China mainland is unticked above).
- "iPhone and iPad Apps on Apple Silicon Macs": choose **Do not make available**.

---

## Step 3. App Privacy (left menu → App Privacy)

- **Privacy Policy URL:** `https://www.nestiy.com/privacy-policy.html` (sections 14 and 19)
- **Do you or your third-party partners collect data from this app?** Yes

Choose these data types. For **every** one the answers are the same:
*Used for:* **App Functionality** only. *Linked to the user's identity:* **Yes**. *Used for tracking:* **No**.

| Category | Data type | Why |
| --- | --- | --- |
| Contact Info | Name | The account's display name |
| Contact Info | Email Address | The account's sign-in email (also from Apple or Google sign-in) |
| User Content | Photos or Videos | Photos the user adds to notes, designs and minutes |
| User Content | Audio Data | Nestiy Record's recording, sent to transcribe it **only** when the user allows the AI ("Improve accuracy with AI"); not kept |
| User Content | Other User Content | Notes, designs, meeting minutes, calendar events and their files, guest emails the user types, and the meeting conversation sent to write the minutes |
| Identifiers | User ID | The Nestiy account ID |

Do **not** choose: Location, Contacts, Browsing/Search History, Health, Financial Info, Purchases,
Usage Data, Diagnostics, Device ID, Advertising Data, or Emails or Text Messages.
- The country the user picks for public holidays is part of the account, not location tracking.
- Guest emails for invitations are typed by the user (Other User Content); the app doesn't read the
  phone's contacts.

**Firebase Analytics (from version 1.0.1, install counting for Google Ads):** also add these two, each
*Used for:* **Analytics** and **Third-Party Advertising** (measuring the Google Ads campaign), *Linked to the
user's identity:* **No**, *Used for tracking:* **No**:

| Category | Data type | Why |
| --- | --- | --- |
| Usage Data | Product Interaction | App opens (first_open) counted by Firebase Analytics |
| Identifiers | Device ID | Firebase's app-instance ID (not Apple's advertising ID) |

**Tracking:** No (no advertising ID, no tracking prompt, no data brokers). Then **Publish**.

---

## Step 4. Age Rating (App Information → Age Rating → Edit)

Answer **None** / **No** to everything:

| Question | Answer |
| --- | --- |
| Parental controls, age assurance | No |
| Unrestricted web access | No (only nestiy.com's privacy policy and contact page open) |
| User-generated content shared with others | No (each account's Offices are private) |
| Messaging or chat | No |
| Advertising | No |
| Violence, sexual content, profanity, horror, drugs, alcohol, tobacco | None |
| Medical or wellness topics | No |
| Gambling, simulated gambling, contests, loot boxes | None / No |

If the form asks about AI-generated content or an AI assistant: **Yes**, it writes meeting minutes and
task reports from the user's own meetings only (no open chat). The result stays **4+**.

---

## Step 5. Version page (left menu → iOS App → 1.0 Prepare for Submission)

### 5a. Screenshots

Upload **01 to 09** in order (drag them in; App Store Connect keeps the file order).

| Tab in App Store Connect | Folder | Size | |
| --- | --- | --- | --- |
| iPhone 6.9" (or "iPhone with Dynamic Island, large") | `store/appstore/iphone-large/` | 1320 × 2868 | required |
| iPhone 6.3" | `store/appstore/iphone/` | 1206 × 2622 | optional (App Store Connect scales the 6.9" ones) |

| # | Caption on the image |
| --- | --- |
| 01 | Today, your week and what's next |
| 02 | Notes for each Office |
| 03 | Meeting minutes, step by step |
| 04 | Send minutes with one tap |
| 05 | Nestiy writes the minutes |
| 06 | A calendar with public holidays |
| 07 | Write, draw and highlight |
| 08 | Measure rooms and layouts |
| 09 | Light and dark themes |

No App Preview video needed.

### 5a+. Header and Search Results artwork

In the artwork box with the **Header** and **Search Results** tabs:
- **Header** tab → **Upload** → `store/featuring/header-5244x2950.png`
- **Search Results** tab → **Upload** → `store/featuring/search-results-3840x1646.png`

Then **Preview** to check the crop. The artwork has no text: Nestiy celebrating with sound waves (Nestiy
Record), the app icon, a checklist note, a calendar page and a microphone. The important parts are in
the middle, so Apple's crops keep them. To make them again: `python3 store/feature_art.py`.

### 5b. Promotional text (170 max)

```
Nestiy listens to your meeting, asks who is talking and writes professional minutes with decisions and action items. Notes, designs and calendars too, synced online.
```

### 5c. Description (4000 max)

```
My Office brings your nestiy.com notes, designs, meeting minutes and calendars to your iPhone. Sign in with your Nestiy account and Nestiy, your friendly helper, is by your side.

NESTIY RECORD
• Put your iPhone on the table and Nestiy listens to the meeting
• Nestiy tells the voices apart and asks "Who is talking?" when someone new speaks
• Check and correct the conversation, then Nestiy writes professional minutes: a summary, who raised what and who agreed, decisions and action items
• Already taking minutes? Tap the mic and Nestiy carries on the same meeting
• Meetings in English, Malay, Chinese, Tamil and many more languages
• Accurate transcripts with AI, or keep everything on your iPhone: your choice, asked before anything is sent

MEETING MINUTES, STEP BY STEP
• Pick a template and Nestiy walks you through it: details, attendees, agenda, discussion, decisions and action items
• Choose owners straight from the attendee list
• Continue from an earlier meeting, so nothing gets lost between weeks
• Email the minutes as a PDF to everyone in one tap
• Send each owner a calendar reminder for their action item

ASK NESTIY
• Stuck on an action item? Ask Nestiy for next steps, a checklist, an email draft or research on the options

NOTES THAT FEEL LIKE PAPER
• Type on ruled lines, or write and draw with the pen
• Coloured pens, highlighter, eraser and shapes
• Lists, tables and photos
• Add an empty line anywhere: the lines below move down, onto a new page if needed
• Copy a whole note in one go

DESIGNS AND LAYOUTS
• Draw rooms and layouts on a grid
• Measure lengths and areas to scale (1:50, 1:100 and more)
• Add a calculation box, for example to work out how much carpet a room needs

CALENDAR
• Today first, then your week, then what's coming up day by day
• Public holidays for your country, with a festive Nestiy for each one
• Invite guests by email; events go to their Google, Outlook or Apple calendar
• Repeating events, and events marked completed, cancelled or rescheduled, with notes and files for every date

ONE ACCOUNT, EVERYWHERE
• Sign in with Apple, Google or email, or try it without an account first
• Everything syncs with My Office on nestiy.com, so you can carry on at your desk
• Light and dark themes
• No ads, no tracking

Terms of Use: https://www.nestiy.com/terms.html
Privacy Policy: https://www.nestiy.com/privacy-policy.html

Questions or ideas? Write to hello@nestiy.com. We'd love to hear from you.
```

### 5d. Keywords (100 max, comma separated, no spaces after commas)

```
meeting,minutes,notes,recorder,transcribe,agenda,calendar,tasks,AI,assistant,office,team,planner
```

### 5e. URLs and copyright

| Field | Value |
| --- | --- |
| Support URL | `https://www.nestiy.com/#contact` |
| Marketing URL (optional) | `https://www.nestiy.com/my-office` |
| Copyright | `2026 Nestiy` |

### 5f. Build

Build → **+** → choose build **116 or later**. It won't ask about encryption:
`ITSAppUsesNonExemptEncryption` is NO in the app (only the standard HTTPS built into iOS).

There is no "In-App Purchases and Subscriptions" section to fill in. If App Store Connect shows one,
leave it empty.

### 5g. General App Information

- App icon: from the build.
- Version: `1.0.0`
- Copyright: `2026 Nestiy`
- Routing app coverage file: none.

### 5h. App Review Information

| Field | Value |
| --- | --- |
| Sign-in required | **Yes** |
| User name | the demo account email (step 0), e.g. `appreview@nestiy.com` |
| Password | its password |
| Contact: first and last name, phone, email | yours |
| Attachment | none needed |

**Notes** (paste):

```
My Office is the free mobile companion of My Office on nestiy.com: it shows and edits the same notes, designs, meeting minutes and calendars as the website, with the same Nestiy account. The demo account above has sample data. You can also tap "Try it without an account" to use the app as a guest (guest data is kept only until the app closes).

Sign-in: email, Sign in with Apple and Sign in with Google are on the sign-in screen. New users can create a free account in the app. To delete an account: Me → Delete account.

Account limits: the app contains no in-app purchases and no prices, plans, memberships, or links or calls to action to buy anything (guideline 3.1.3(f)). Nestiy accounts have usage limits (by default 2 notes, 2 designs, 2 meeting minutes, 1 calendar and 10 MB of storage), which the website sets for each account. When one is reached, the app only shows a notice saying which limit was reached, and the plain-text line 'Manage your account at nestiy.com' (not a link).

Nestiy Record (Minutes tab → Nestiy Record, or the microphone in any minutes): before every recording the user must confirm that recording is allowed in the room and that everyone present knows and agrees to be recorded, and the start screen shows a privacy note. On first use the app downloads open-source speech models (about 150 MB) from the sherpa-onnx project on GitHub; listening, the live transcript and telling voices apart then run on the device. Before anything leaves the phone, the app asks permission and names the AI provider (Google Gemini, through our server nestiy.com) — guideline 5.1.2(i). If the user allows it, when recording stops the recording is sent to nestiy.com to make an accurate transcript, the user can choose to check and correct the conversation, and its text is then sent to write the minutes and action items; neither is stored by us or the AI provider. If the user chooses "Keep it on this phone", nothing is sent and the phone's own transcript is saved. The microphone is used only while Nestiy Record is listening; the "audio" background mode keeps a long meeting recording if the screen locks. To test quickly: open the demo minutes, tap the microphone at the top, speak for 20 seconds, tap Stop, then choose Write the minutes (or Check first to see the conversation).

Ask Nestiy (on an action item) also asks permission and names the AI provider before sending the task and the minutes' text. "Email the minutes" and calendar invitations send emails from our server only to addresses the user enters.

There are no ads and no tracking.
```

### 5i. Version Release

Choose **"Manually release this version"**, so you pick the launch day after approval.

Then **Add for Review** (top right) → **Submit to App Review**.

---

## Step 6. Export compliance

Nothing to answer: `ITSAppUsesNonExemptEncryption` is `NO` in the app.

---

## Step 7. What App Review checks, and how My Office meets it

| Guideline | How My Office meets it |
| --- | --- |
| 2.1 App completeness | Demo account with sample data; all links open; no placeholder content |
| 2.3.3 Screenshots | Real app screens of the current version |
| 2.5.4 Background modes | "audio" is used only to keep recording a meeting while the screen is locked |
| 3.1.1 / 3.1.3(f) Payments | A free companion app to nestiy.com: nothing is sold in the app, and no prices, plans, memberships, purchase buttons, links or calls to action to buy. The limit notice only says which limit was reached, plus the plain-text line "Manage your account at nestiy.com" (not a link) |
| 4.2 Minimum functionality | Native page editor, drawing and measuring, meeting wizard, calendar, on-device speech recognition |
| 4.8 Login services | Sign in with Apple next to Google and email |
| 5.1.1(v) Account deletion | Me → Delete account deletes the account and its data |
| 5.1.1 Purpose strings | Microphone (Nestiy Record), Camera and Photos (photos in notes) each say what they're for |
| 5.1.2(i) Sharing with AI | Nestiy Record and Ask Nestiy ask permission first and name the provider (Google Gemini); "Keep it on this phone" sends nothing |
| 5.1.1 Privacy policy | nestiy.com/privacy-policy.html, sections 14 (My Office) and 19 (Nestiy Record) |

---

## Updating to a new version (1.0.1, build 121)

1. **iOS App → + (next to "iOS App") → 1.0.1**.
2. **What's New in This Version** (paste):

```
• Nestiy Record: a calm listening screen while it records, and at the end you choose to check the conversation first or go straight to the minutes
• Minutes are cleaner: they keep the summary, decisions and action items, without the full conversation
• Before every recording, confirm that recording is allowed and everyone in the room agrees
• Notes: Select lines to copy, move up or down, or delete several lines at once
• Typing past the end of a line now moves the next lines down instead of joining them
• Calendar opens on today and refreshes when you come back to the app
```

3. **Build → 121 (1.0.1)**. Export compliance: nothing to answer.
4. **App Privacy**: add the two Firebase Analytics rows in Step 3 (Product Interaction, Device ID), then **Publish**. This must be done before you submit, or App Review will reject the build.
5. **App Review Information → Notes**: use the notes in 5h, with the last line changed to:
   `There are no ads in the app and no tracking. From 1.0.1 the app counts installs with Firebase Analytics (without the advertising ID, not linked to the user, no tracking prompt needed) so we can measure our Google Ads campaign.`
6. Screenshots, description and keywords stay the same. **Manually release this version** → **Add for Review** → **Submit to App Review**.

---

## Step 8. After you submit

### If App Review writes back

Answer in App Store Connect → the app → **App Review** (the message thread). Review is paused until
you reply.
- **2.1 "We were unable to sign in"**: check the demo account works and Sign in with Apple is set
  (`apple_client_ids`). Reply "Resolved" with the account details again.
- **3.1.1 / 3.1.3 (payments)**: reply that My Office is a free companion app to nestiy.com
  (3.1.3(f)): it contains no purchases and no calls to action to buy, and the limit notice only says
  which limit was reached, with the plain-text line "Manage your account at nestiy.com" (not a link).
- **5.1.2(i) (AI / third-party sharing)**: reply with the Nestiy Record paragraph from the notes: the
  permission box names Google Gemini, nothing is sent without "Allow", and nothing is stored.
- **2.5.4 (background audio)**: reply that the audio background mode only keeps an ongoing meeting
  recording when the screen locks; the app plays no audio in the background.
- Anything else: paste their message to me and I'll draft the reply and any fix.

### If review is slow (more than 2–3 days in "Waiting for Review")

1. Look for an unanswered message from Apple on the app's **App Review** page, and in your email.
2. Check **Business → Agreements** for anything pending.
3. If nothing is waiting on you, ask for an expedited review:
   https://developer.apple.com/contact/app-store/?topic=expedite (use it sparingly).

---

## Making the images again (after the app changes)

```bash
flutter test test/store_screenshots_test.dart --update-goldens --dart-define=STORE_SHOTS=../store/raw
python3 store/frame.py
python3 store/feature_art.py
```

`store/raw/` has the same screens without captions.
