# Smart Office (iPhone and Android)

The Nestiy Smart Office app. It uses the **same accounts, Offices and plan limits as the
Smart Office website** (www.nestiy.com/workplace.html): it talks to the website's PHP API in
`nestiysg/WebSite` → `api/`, which stores everything in the website's MySQL database.
It does not use Firebase, and it is a separate app from the Nestiy home app (`nestiysg/nestiymainapp`).

## What it does

- **Sign in / create account** with email and password, Google, or Apple (iPhone). An account made in
  the app works on the website and the other way round.
- **My Offices**: every Office saved on the website, plus new ones made in the app.
- **Notes, designs and meeting minutes**: pages look the same as on the website (same layout, font
  and wrapping). In the app you can:
  - type on the lines of a page (long text flows onto the next lines, as on the website),
  - edit text boxes and lists, fill in table cells (with *Next* to move along), add or delete rows,
  - add text boxes and photos (camera or library), add and delete pages,
  - create meeting minutes from the same six templates as the website,
  - share any item as a PDF.
  Drawing shapes, lines and freehand on designs stays on the website; the app shows them and can delete them.
- **Autosave** about a second after each change. If the same Office was saved somewhere else in the
  meantime (for example on the website), the app asks whether to load the latest or keep its own
  version instead of silently overwriting it.
- **Plan limits come from the account.** The free plan allows 2 notes, 2 designs, 2 meeting minutes
  and 10 MB, the same as the website (admins change them in the website's Admin > Plans).
  The server checks every save, and the app explains the limit before creating something new.
- **Account**: plan and usage, name, password, sign out, delete account.

### Buying plans

On iPhone and iPad, Pro is bought in the app with **In-App Purchase** (Account → Go Pro, or from a
plan-limit message): non-renewing App Store products for 1 or 12 months, the same plans as on the
website. The server checks each purchase with Apple and adds it to the account
(`billing.php?action=apple_verify`), so Pro also works on the website and on other devices; plans
bought on the website work in the app too. The app never links to buying elsewhere.
See `docs/app-store-iap-setup.md` (App Store Connect) and `docs/website-apple-iap.md` (server).
On Android nothing is sold in the app yet (Google Play Billing would be needed).

## Look and feel

A light "fairy sky" theme built around **Nestiy**, the Nestiy character (`brand/`):
a soft blue-to-lavender sky with a few sparkles, white frosted cards, coral pill buttons (Nestiy's
roof), blue and lavender accents (chimney and wings), and rounded Nunito headings.
The app icon, splash screen and sign-in header use the **official Nestiy logo**, unchanged (the
same files as the Nestiy app in `nestiysg/nestiymainapp`); the character never replaces it.
Nestiy is the in-app assistant: it greets people on the sign-in screen, greets people on My Offices,
appears in empty states (sleeping, working), on errors and plan limits (oops) and while loading
(thinking). The pose images in `assets/nestiy/` are renders of `brand/nestiy/`; re-export
them from there if the character changes. Document pages stay white paper, like the website.

## Before the first release

1. **Website**: upload the API from `nestiysg/WebSite`, branch `claude/youthful-noether-jrxjms` (release 52 or later: list styles need 49, "Ask Nestiy" questions 50, calendar invitations 51, country and Go Pro links 52).
   Keep your live `api/config.php` and only add
   `'apple_client_ids' => ['com.nestiy.smartoffice'],`. New tables are created automatically.
2. **Bundle ID**: `com.nestiy.smartoffice` on both platforms. If you choose another, change it in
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
| `lib/api`, `lib/services` | API client (token sign-in), accounts, Offices, plan checks |
| `lib/office` | The Office format: page layout, drawing, minutes templates, edits. Ported from the website's `assets/js/workplace.js`; keep the two in step when the website's format changes. |
| `lib/modules` | Screens: sign-in, My Offices, an Office, the page editor, account |

The app keeps each Office as the JSON the website saved and changes only what it edits, so anything
the website adds later is kept when the app saves.
