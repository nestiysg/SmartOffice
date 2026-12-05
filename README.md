# My Office (iPhone)

The app is called **My Office** (it was called Smart Office); the iPhone bundle ID is `com.nestiy.myoffice`; Android stays `com.nestiy.smartoffice` (Google Play can't change it); the code name stays `smart_office`.

The Nestiy My Office app, the **free mobile companion of My Office on nestiy.com**. It uses
the **same accounts, Offices and account limits as My Office on the website** (www.nestiy.com/workplace.html): it talks to the website's PHP API in
`nestiysg/WebSite` → `api/`, which stores everything in the website's MySQL database.
It does not use Firebase, and it is a separate app from the Nestiy home app (`nestiysg/nestiymainapp`).

## What it does

- **Sign in / create account** with email and password, Google, or Apple (iPhone). An account made in
  the app works on the website and the other way round.
- **Tabs: Calendar, Minutes, Notes, Design, Me.** Minutes, Notes and Design each pick an Office in
  a drop-down at the top (remembered on the phone) and show only that kind of item. Every tab has a
  **New Office** button at the top; *Me → Your Offices* lists, opens and deletes Offices.
- **Calendar**: today's events first, then the week, then *Coming up* under a title for each date.
  A rescheduled event keeps every date: the moved dates stay pink and only the date that was held
  (or cancelled) turns green (or red). Opening any of them shows the whole series, latest on top,
  with each date's notes and attached files (`event['files']`, kept in the event, up to 4 MB each).
- **Nestiy Record** (Minutes tab, and the mic button in minutes being written): listens to a meeting
  **on the phone** (after the user confirms, each time, that recording is allowed in the room and everyone knows), tells the voices apart and asks "Who is talking?" for each new voice (skipped:
  "Person 1", "Person 2"…). The first box also asks the meeting language (English unless changed). With
  **Improve accuracy with AI** on, the recording is packed as FLAC on the phone and sent to the website when
  recording stops, where Gemini 2.5 Flash-Lite writes an accurate transcript with the names given (a few cents
  per hour; nothing is kept). Then the website's AI (`minutes.php?action=summarise`) writes the minutes professionally: a summary, the
  discussion point by point (who raised what, who agreed), decisions and action items with owners and
  due dates (the conversation itself isn't kept in the minutes). While recording it shows Nestiy listening, not the
  words; at the end it asks whether to check the conversation first. Started from minutes already being written, it adds
  this after the current meeting and puts new speakers in the attendee list. Without the AI (guest,
  older website, error) it saves what each person said. The speech models (about 150 MB: Silero VAD,
  Moonshine tiny English, NeMo TitaNet small) are downloaded once from the sherpa-onnx releases; with the
  switch off, no audio leaves the phone. `test/nestiy_record_test.dart` can listen to real speech on a computer.
- **Notes, designs and meeting minutes**: pages look the same as on the website (same layout, font
  and wrapping). In the app you can:
  - type on the lines of a page (long text flows onto the next lines, as on the website),
  - edit text boxes and lists, fill in table cells (with *Next* to move along), add or delete rows,
  - add text boxes and photos (camera or library), add and delete pages,
  - add an empty line between written lines (the lines below move down, onto a new page if needed),
  - copy all the text of a note, design or minutes at once (*Copy all*),
  - create meeting minutes from the same six templates as the website,
  - share any item as a PDF.
  Drawing shapes, lines and freehand on designs stays on the website; the app shows them and can delete them.
- **Autosave** about a second after each change. If the same Office was saved somewhere else in the
  meantime (for example on the website), the app asks whether to load the latest or keep its own
  version instead of silently overwriting it.
- **Limits come from the account.** The website sets each account's limits (notes, designs, meeting
  minutes, calendars, storage) and checks them on every save. The app checks the same limits before
  creating something new.
- **Account**: name, country, password, sign out, delete account.

### Nothing is sold in the app (App Store guideline 3.1.3(f))

The app is the free companion of nestiy.com. It has **no in-app purchases** and shows **no plans,
prices, memberships, upgrades or links or buttons to buy**, not even "visit nestiy.com". Plans live
on the Nestiy account and are only bought on the website; a plan bought there simply applies in the app.
Nobody sees anything about limits until they reach one. Then `lib/widgets/limit_notice.dart` shows
only which limit was reached ("Your account has reached its limit for notes."), in text made in the
app; the server's own message is never shown, because it can mention plans.
`test/screens_test.dart` (`expectNoSalesWords`) and `test/limit_notice_test.dart` fail if sales words
appear on screen. Keep it that way in every change, including screenshots and the App Store listing.

The app is **iPhone only** (`TARGETED_DEVICE_FAMILY = 1`).

## Look and feel

The **My Wallet look** (owner's choice, Nov 2026), shared with My Wallet: Manrope, Nestiy green
(`#2E7D32` / `#70B275`) for actions and highlights, white cards with a thin border on a flat
near-white page, and warm green-tinted greys in the dark theme (`lib/app/theme.dart`). Each tab has the
official logo beside its title (`ScreenHeader`).
The assistant is **Eggi**, the round white Nestiy robot head with the cyan eyes (`brand/eggi/`): it greets
people, appears in empty states, on errors and limits, while loading, and dressed up for public
holidays. The app icon is the owner's artwork and the splash screen and sign-in header use the
**official Nestiy logo**, unchanged; the character never replaces it. Document pages stay white paper
in Inter, like the website.

## Before the first release

1. **Website**: upload the API from `nestiysg/WebSite`, branch `claude/youthful-noether-jrxjms` (release 52 or later: list styles need 49, "Ask Nestiy" questions 50, calendar invitations 51, country 52).
   Keep your live `api/config.php` and only add
   `'apple_client_ids' => ['com.nestiy.myoffice'],`. New tables are created automatically.
2. **Bundle ID**: `com.nestiy.myoffice` on iPhone, `com.nestiy.smartoffice` on Android. If you choose another, change it in
   Xcode, in `android/app/build.gradle.kts` (`applicationId`), and in `apple_client_ids`.
3. **Sign in with Google**: in the Google Cloud project that has the website's OAuth client ID:
   - the **iOS** OAuth client (bundle ID above) is set up: its client ID is in
     `ios/Runner/Info.plist` (`GIDClientID`), its *reversed* client ID in `CFBundleURLSchemes`, and
     `AppConfig.googleIosClientId` in `lib/app/config.dart`. Change all three together;
   - create an **Android** OAuth client with package `com.nestiy.smartoffice` and the SHA-1 of your
     upload and Play signing keys.
   The app asks the website for its client ID, so no server change is needed.
4. **Sign in with Apple**: in Apple Developer > Identifiers, enable *Sign in with Apple* for the bundle
   ID (the app's entitlement file is already set up).
5. **Android signing**: create `android/key.properties` (not committed) with `storeFile`,
   `storePassword`, `keyAlias` and `keyPassword`.
6. **Store listings** need the privacy policy URL (https://www.nestiy.com/privacy-policy.html), and
   both stores need to know that accounts can be deleted in the app (Account > Delete account).

## Develop

```sh
flutter pub get
flutter run                                   # uses https://www.nestiy.com
flutter run --dart-define=NESTIY_SITE=http://10.0.2.2:8099   # a local copy of the website (Android emulator)
```

Tests:

```sh
flutter test                                  # unit and screen tests
# against a local copy of the website's API (SQLite, no MySQL needed):
#   cd ../WebSite && NESTIY_SQLITE=/tmp/so.sqlite php -S 127.0.0.1:8099 -t .
flutter test test/api_integration_test.dart --dart-define=NESTIY_SITE=http://127.0.0.1:8099
```

## Code map

| Folder | What is in it |
| --- | --- |
| `lib/api`, `lib/services` | API client (token sign-in), accounts, Offices, limit checks |
| `lib/office` | The Office format: page layout, drawing, minutes templates, edits. Ported from the website's `assets/js/workplace.js`; keep the two in step when the website's format changes. |
| `lib/modules` | Screens: sign-in, the tabs (`home/`), Offices, an Office, the page editor, calendar, account |
| `lib/record` | Nestiy Record: model download, microphone, the on-phone listening engine and its screen |

The app keeps each Office as the JSON the website saved and changes only what it edits, so anything
the website adds later is kept when the app saves.
