# App Store Connect: setting up Pro (In-App Purchase)

These are one-time steps for the account holder. Apple needs all of them before it reviews a
version that sells Pro.

## 1. Agreements, tax and banking

App Store Connect → **Business** (Agreements, Tax, and Banking): accept the **Paid Apps**
agreement and fill in the bank account and tax forms. In-App Purchases don't work until the
status is **Active**.

Optionally, join the **App Store Small Business Program**. Apple then takes 15% instead of 30%.

## 2. Create the two products

App Store Connect → your app → **Monetization → In-App Purchases → +**:

| Type | Reference name | Product ID | Price | Display name | Description |
| --- | --- | --- | --- | --- | --- |
| **Non-Renewing Subscription** | Pro 1 month | `com.nestiy.smartoffice.pro.1month` | about SGD 9.90 | Pro — 1 month | 1 month of Nestiy Pro: no limits on notes, minutes, designs and calendars, more storage. |
| **Non-Renewing Subscription** | Pro 12 months | `com.nestiy.smartoffice.pro.12months` | about SGD 99 | Pro — 12 months | 12 months of Nestiy Pro: no limits on notes, minutes, designs and calendars, more storage. |

The **Product IDs must be exactly these**, because the app and the website use them.

For each product, set the price (Apple's nearest price point), add the English display name
and description, and add a **review screenshot**: the Pro page in the app, at 1290 × 2796 or
any iPhone size. In the review notes, write: "Unlocks Nestiy Pro for the signed-in account for
1 (or 12) months; does not renew."

The status should become **Ready to Submit**.

## 3. Refund notifications

App Store Connect → your app → **App Information → App Store Server Notifications**. Set both
the production URL and the sandbox URL to:

```
https://www.nestiy.com/api/billing.php?action=apple_notify
```

and choose **Version 2**.

## 4. A Sandbox tester (for TestFlight)

**Users and Access → Sandbox → Test Accounts → +**. Use a new email address that isn't an Apple
Account. On the iPhone, sign in under **Settings → Developer → Sandbox Apple Account**, or wait
until TestFlight asks. Sandbox purchases are free.

## 5. Submitting

1. On the version page, under **In-App Purchases and Subscriptions**, add **both** products, so
   they are reviewed together with the build.
2. **App Review Information.** Give a demo account (email and password) that is on the free
   plan, and in Notes write:

   > Pro is sold with In-App Purchase (non-renewing, 1 or 12 months) on Account → Go Pro, or
   > when a free-plan limit is reached. A Pro plan bought on nestiy.com also works in the app
   > (same account), as guideline 3.1.3(b) allows, and the same plans are available in the
   > app with In-App Purchase. The app has no links or buttons to buy elsewhere.

3. **The website must have the `apple_verify` action live first** (see
   `docs/website-apple-iap.md`). Otherwise a reviewer's test purchase can't be added to the
   account, and Apple rejects the app.
