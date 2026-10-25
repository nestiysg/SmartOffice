# Uploading to TestFlight from GitHub

`.github/workflows/ios-testflight.yml` builds the app on GitHub's Macs and uploads it to
TestFlight. It works like the one for the main Nestiy app. It runs on every push to `main` or
`claude/smart-office-updates`, and from **Actions → iOS TestFlight → Run workflow** (once the file
is on `main`) or **Re-run jobs** on an earlier run.

Each run uploads build number **100 + the run number** (101, 102, …), so it is always higher
than the builds uploaded from Xcode (up to 6). The version comes from `pubspec.yaml` (1.0.0).
About 10 minutes after the run finishes, the build appears in TestFlight.

## One-time setup: six repository secrets

GitHub doesn't share secrets between repositories, so add them to **this** repository:
**nestiysg/SmartOffice → Settings → Secrets and variables → Actions → New repository secret**.
Until all six are there, the run stops at its first step and lists the missing ones.

| Secret | What to put in it | Same as the main Nestiy app? |
| --- | --- | --- |
| `APPLE_CERTIFICATE_P12_BASE64` | The Apple Distribution certificate (.p12), base64 | Yes, the same .p12 |
| `APPLE_CERTIFICATE_PASSWORD` | The password of the .p12 | Yes |
| `APPLE_PROVISIONING_PROFILE_BASE64` | An **App Store** profile for `com.nestiy.smartoffice`, base64 | **No, a new one** (see below) |
| `APP_STORE_CONNECT_KEY_ID` | The App Store Connect API key ID | Yes, the same key |
| `APP_STORE_CONNECT_ISSUER_ID` | The issuer ID | Yes |
| `APP_STORE_CONNECT_KEY_P8` | The whole text of the `AuthKey_….p8` file | Yes |

To get the base64 text on a Mac: `base64 -i file.p12 | pbcopy`, then paste it into the secret.

### The provisioning profile for Smart Office

1. [developer.apple.com → Certificates, Identifiers & Profiles → Profiles → +](https://developer.apple.com/account/resources/profiles/add).
2. Choose **App Store Connect** under Distribution, then **Continue**.
3. App ID: **com.nestiy.smartoffice**. Certificate: the same Apple Distribution certificate as
   the .p12. Name it, for example, "Smart Office App Store".
4. Download it and add it as `APPLE_PROVISIONING_PROFILE_BASE64`:
   `base64 -i Smart_Office_App_Store.mobileprovision | pbcopy`.

The App ID already has Sign in with Apple and In-App Purchase, and the profile includes both.

## Testing a build

TestFlight on the iPhone → Smart Office → **Install**. To test buying Pro, sign in under
**Settings → Developer → Sandbox Apple Account** with a Sandbox tester. Sandbox purchases are
free. Pro is only added to the account once the website has the `apple_verify` action
(`docs/website-apple-iap.md`). Until then, the app keeps the purchase and adds it later.
