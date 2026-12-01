# My Office by Nestiy: Google Play publishing guide

Everything to do in Google Play Console (https://play.google.com/console), in order. Package
`com.nestiy.smartoffice`, version 1.0.0. Same story as the App Store: **the free companion of My Office
on nestiy.com**, nothing sold in the app, the same Nestiy account.

## Files you upload (folder `store/play/`)

| What | File(s) | Size |
| --- | --- | --- |
| App icon | `store/play/app-icon-512.png` | 512 × 512 |
| Feature graphic | `store/play/feature-graphic-1024x500.png` | 1024 × 500 |
| Phone screenshots (2–8) | `store/play/phone/01-home.png` … `08-design.png` | 1080 × 1920 |
| The app (App Bundle) | `app-release.aab` from the GitHub "Android build" run (step 2) | |

No tablet screenshots needed (optional). To make the images again: `python3 store/play_frame.py` and
`python3 store/feature_art.py`.

---

## Step 0. Before you start (checklist)

- [ ] **Your Play developer account type.** In Play Console → Settings → Developer account:
      - **Organisation** account: you can publish to Production straight away.
      - **Personal** account created after November 2023: Google requires a **closed test with at
        least 12 testers who stay opted in for 14 days** before you can apply for Production. Start
        that today (step 6) and apply for Production after 14 days.
- [ ] **Website v110 is live** (asked of the website team): https://www.nestiy.com/delete-account
      explains how to delete an account (Play needs this link, step 4e). Websites v105–v109 too.
- [ ] **Demo account for Google's review:** the same normal account as for Apple, e.g.
      `appreview@nestiy.com`, with sample Offices, notes, minutes and a calendar.
- [ ] **Try the Android test APK** on an Android phone (from the GitHub "Android build" run → Artifacts
      → my-office-android → `app-release.apk`): sign in with email, open a note, the calendar, and
      Nestiy Record. Google sign-in only works after step 3.

---

## Step 1. Create the app

Play Console → **Create app**:

| Field | Value |
| --- | --- |
| App name | `My Office by Nestiy` |
| Default language | English (United Kingdom) — or English (United States) |
| App or game | App |
| Free or paid | **Free** (can't be changed later) |
| Declarations | tick Developer Program Policies and US export laws |

---

## Step 2. The upload key and the App Bundle

Google signs the app for users (**Play App Signing**); you sign each upload with your own **upload
key**. You make the upload key once and keep it safe (if it's lost, Google can reset it, but it takes
days).

### 2a. Make the upload key (on your Mac, in Terminal)

```bash
keytool -genkeypair -v -keystore my-office-upload.jks -alias upload \
  -keyalg RSA -keysize 2048 -validity 10000
```

It asks for a password (remember it) and your name/organisation. Keep `my-office-upload.jks` and the
password in your password manager; never email or commit them.

### 2b. Give it to the GitHub build (four repository secrets)

GitHub → **nestiysg/SmartOffice → Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | the output of `base64 -i my-office-upload.jks \| pbcopy` (then paste) |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | the key password (the same one unless you chose another) |

Then tell me "**build Android**" and I'll start the Android build. Its log says "Signing with the upload
key". Download **Artifacts → my-office-android → `app-release.aab`**.

(Without the secrets the bundle is signed with a test key and Play refuses it.)

---

## Step 3. Google sign-in on Android

Google sign-in on Android works only when Google Cloud knows the app's signing fingerprints.

1. Upload the bundle once to **Internal testing** (step 6a). Then Play Console → **Test and release →
   Setup → App signing** shows two certificates: **App signing key** and **Upload key**. Copy the
   **SHA-1** of each.
2. Google Cloud Console → the **same project** as the website's Google sign-in → **APIs & Services →
   Credentials → Create credentials → OAuth client ID → Android**:
   - Package name: `com.nestiy.smartoffice`
   - SHA-1: the **App signing key** SHA-1 → Create.
   - Do it again with the **Upload key** SHA-1 (one Android client per SHA-1).
3. Nothing to change in the app or the website: the app already uses the website's web client for
   Google sign-in, which nestiy.com accepts.

Sign in with Apple isn't shown on Android (it's an Apple feature); email and Google are.

---

## Step 4. App content (Policy → App content) — answer every section

### 4a. Privacy policy
`https://www.nestiy.com/privacy-policy.html`

### 4b. App access
**All or some functionality is restricted** → Add instructions:
- Name: `Demo account`
- Username / password: the demo account (step 0)
- Instructions: `Sign in with email on the first screen. The account has sample Offices, notes, meeting minutes and a calendar. Nestiy Record: Minutes tab → Nestiy Record (it downloads speech models once, about 150 MB).`

### 4c. Ads
**No, my app does not contain ads.**

### 4d. Content rating (IARC questionnaire)
- Email: yours. Category: **Utility, Productivity, Communication or Other**.
- Violence, sexuality, language, controlled substances, gambling: **No** to all.
- Does the app let users interact or exchange content with other users? **No** (each account's Offices
  are private; emails go only to addresses the user types).
- Does the app share the user's location with others? **No**.
- Does the app allow purchases of digital goods? **No**.
- Does the app contain AI-generated content? **Yes** — meeting minutes and task reports written from the
  user's own meetings, with an in-app **Report AI content** button.
- Result: **Everyone / PEGI 3** (or the lowest rating offered).

### 4e. Data safety

**Data collection and security**
- Does your app collect or share any of the required user data types? **Yes**
- Is all of the user data collected by your app encrypted in transit? **Yes**
- Do you provide a way for users to request that their data is deleted? **Yes** → URL:
  `https://www.nestiy.com/delete-account`

**Data types** (for each: Collected **Yes**, Shared **No**, Processed ephemerally as noted, Required or
optional as noted, Purposes **App functionality** and, for account data, **Account management**):

| Category → type | Ephemeral? | Required? | Why |
| --- | --- | --- | --- |
| Personal info → Name | No | Required | Account display name |
| Personal info → Email address | No | Required | Sign-in email (also Google sign-in) |
| Personal info → User IDs | No | Required | The Nestiy account ID |
| Photos and videos → Photos | No | Optional | Photos added to notes, designs and minutes |
| Audio → Voice or sound recordings | **Yes** | Optional | Nestiy Record's recording, only when the user allows the AI; transcribed and deleted |
| Files and docs → Files and docs | No | Optional | Files attached to calendar events |
| App activity → Other user-generated content | No | Optional | Notes, designs, minutes, calendar events, guest emails typed |

Not collected: location, contacts, calendar (the device's), messages, financial, health, web browsing,
app interactions/analytics, crash logs, device IDs.

"Shared: No" is right: sending data to service providers that work for Nestiy (our server, and Google
Gemini to transcribe and write minutes) is not "sharing" in Play's definition.

### 4f. Target audience and content
- Target age: **18 and over** (a work tool; picking under-13 adds the Families policy).
- Appeals to children? **No**.

### 4g. Other declarations
- News app: **No** · Government app: **No** · Financial features: **None** · Health: **None**
- Advertising ID: **No** (the app doesn't use it)
- Data deletion, Sensitive permissions: nothing else to declare (the microphone is a normal runtime
  permission, used only while Nestiy Record listens).

---

## Step 5. Store listing (Grow → Store presence → Main store listing)

| Field | Value |
| --- | --- |
| App name (30) | `My Office by Nestiy` |
| Short description (80) | `Meeting minutes written with AI, plus notes, designs and calendars.` |
| App icon | `store/play/app-icon-512.png` |
| Feature graphic | `store/play/feature-graphic-1024x500.png` |
| Phone screenshots | `store/play/phone/01-home.png` … `08-design.png`, in order |
| Category | **Productivity** · Tags: Note taking, Calendar, Productivity tools |
| Contact email | `hello@nestiy.com` |
| Website | `https://www.nestiy.com/my-office` |

**Full description (4000)** — paste:

```
My Office brings your nestiy.com notes, designs, meeting minutes and calendars to your phone. Sign in with your Nestiy account and Nestiy, your friendly helper, is by your side.

NESTIY RECORD
• Put your phone on the table and Nestiy listens to the meeting
• Nestiy tells the voices apart and asks "Who is talking?" when someone new speaks
• Check and correct the conversation, then Nestiy writes professional minutes: a summary, who raised what and who agreed, decisions and action items
• Already taking minutes? Tap the mic and Nestiy carries on the same meeting
• Meetings in English, Malay, Chinese, Tamil and many more languages
• Accurate transcripts with AI, or keep everything on your phone: your choice, asked before anything is sent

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
• Sign in with Google or email, or try it without an account first
• Everything syncs with My Office on nestiy.com, so you can carry on at your desk
• Light and dark themes
• No ads, no tracking

AI content can be reported from the app (⋯ → Report AI content).

Terms of Use: https://www.nestiy.com/terms.html
Privacy Policy: https://www.nestiy.com/privacy-policy.html

Questions or ideas? Write to hello@nestiy.com. We'd love to hear from you.
```

Save.

---

## Step 6. Testing tracks and release

### 6a. Internal testing (do this first: it unlocks step 3)
Test and release → **Testing → Internal testing → Create new release**:
- Play App Signing: **Use Google-generated key** (recommended) → accept.
- Upload `app-release.aab` (version code 100+, version name 1.0.0).
- Release name: `1.0.0 (first)` · Release notes: `First release of My Office on Android.`
- Save → Review release → **Start rollout to Internal testing**.
- Testers tab: create an email list with your own Gmail; open the opt-in link on your Android phone and
  install from Play. Then do step 3 (Google sign-in) and try signing in with Google.

### 6b. Closed testing (personal accounts: required, 12 testers for 14 days)
Testing → **Closed testing → Create track** (e.g. "Alpha") → same bundle → add a tester list with **at
least 12** Google accounts (colleagues, friends) → Start rollout. Send them the opt-in link; they must
install and **stay opted in for 14 days**. After 14 days: Dashboard → **Apply for production** (answer
the short questions about the test honestly).

Organisation accounts can skip this.

### 6c. Production
Test and release → **Production → Countries/regions**: add all you want (Google Play isn't available in
China mainland anyway). → **Create new release** → add the same bundle from the library → release notes
→ **Review release** → **Start rollout to Production** (100%).

Google's review usually takes a few hours to a few days. You get an email when it's live.

---

## Step 7. What Google checks, and how My Office meets it

| Policy | How My Office meets it |
| --- | --- |
| Payments | Free, no in-app purchases, no links or calls to action to buy. Limits show only as a plain notice, with the plain-text line "Manage your account at nestiy.com" (not a link) |
| User data / Data safety | Matches step 4e; privacy policy and the delete-account page are public |
| Account deletion | In the app (Me → Delete account) and on the web (nestiy.com/delete-account) |
| AI-generated content | Users can report AI content in the app (⋯ → Report AI content, and under each Ask Nestiy report). AI is used only after the user allows it, naming the provider |
| Permissions | Microphone only while Nestiy Record listens; camera/photos only when adding a photo (system photo picker) |
| Target API level | Built with the current Flutter SDK, which targets Google Play's required Android API level |
| 64-bit, 16 KB pages | The App Bundle includes 64-bit code; the speech engine's libraries are 16 KB aligned |

---

## Step 8. After you submit

- **Rejected for app access**: check the demo account works; add it again in 4b.
- **Data safety mismatch**: compare with 4e; Google sometimes asks to mark Audio as "Processed
  ephemerally" (it is).
- **Google sign-in fails ("error 10")**: step 3 isn't done for that signing key yet.
- Anything else: paste Google's email to me and I'll draft the reply and any fix.

## Updates later

Each new version: tell me "build Android", download the new `app-release.aab` (its version code goes up
by itself), then Production → Create new release → upload → release notes → rollout.
