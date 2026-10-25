# Website: App Store purchases for the Smart Office app

**For the website team.** The Smart Office iPhone / iPad app now sells Pro with Apple's
In-App Purchase. Apple requires this, and rejected the app without it under guideline 3.1.1.
The website needs two new actions in `api/billing.php`. Reference code that has been tested is
in [`docs/website/apple_iap.php`](website/apple_iap.php).

Nothing changes for purchases made on the website (Stripe and PayPal).

## How it works

1. Both the app and the website sell the same Pro plans. In the App Store they are
   **non-renewing subscriptions**: like the website's plans, each one buys a fixed time of
   Pro and never renews by itself.

   | Website plan id | App Store product id | Time |
   | --- | --- | --- |
   | `pro-monthly` | `com.nestiy.smartoffice.pro.1month` | 1 month |
   | `pro-yearly` | `com.nestiy.smartoffice.pro.12months` | 12 months |

   The app reads what Pro includes (the limits) from `billing.php?action=plans`, as it does
   today. Prices come from the App Store.
2. Every purchase carries an **`appAccountToken`** for the signed-in account:
   `sha1("nestiy-user:<user id>")` formatted as `8-4-4-4-12` hex. For example, user 42 gives
   `793a12c1-8c7f-0ae9-c730-5b90c8ec1d5e`. This means a purchase can only be added to the
   account that made it.
3. After the purchase, the app sends Apple's signed transaction to the server:

   ```
   POST billing.php?action=apple_verify      (signed in, as today)
   {"signedTransaction": "<JWS>", "productId": "...", "transactionId": "..."}
   ```

   The server must:
   - **check the JWS**: the `x5c` certificate chain must end in Apple's root certificate,
     each certificate must be signed by the next one, Apple's marker extensions must be
     present, and the ES256 signature must verify;
   - **check the transaction**: bundle id `com.nestiy.smartoffice`, a known product,
     type `Non-Renewing Subscription` or `Consumable`, not revoked, and `appAccountToken` matching this
     account;
   - **record the transaction** (in `apple_transactions`) and a `payments` row with
     provider `apple`, then **`fulfill_payment()`**. This extends the plan exactly as a website
     purchase does, and sends the receipt email;
   - **answer `{"ok": true, "plan": plan_summary(...)}`**.

   It must be **safe to call twice**. The same transaction for the same account answers ok
   again without extending twice.

   **Error codes the app relies on:**
   - `apple_invalid` (400): the transaction is invalid.
   - `apple_other_account` (409): the transaction belongs to another account.

   With these two codes, the app closes the purchase. Any other error (500, timeout, or a
   website without this action) makes the app keep the purchase and send it again later, so
   **a paid purchase is never lost**.
4. Refunds come from **App Store Server Notifications V2**:

   ```
   POST billing.php?action=apple_notify   {"signedPayload": "<JWS>"}   (called by Apple)
   ```

   On `REFUND` or `REVOKE`, mark the payment `refunded` and take the bought time off the
   account.

**Sandbox:** Apple's reviewers and TestFlight testers buy in the **Sandbox** environment
(nothing is charged). The server must accept `environment: "Sandbox"` as well as
`"Production"`, or the app will be rejected again. Sandbox payments are recorded with the note
`App Store Sandbox`, so they can be told apart in the admin page.

## What to add

Checked against website **v69** (`main` at `1826655`). All the functions it uses are there
with the same signatures (`json_out`, `fail`, `require_method`, `require_user`, `body`, `db`,
`create_payment`, `fulfill_payment`, `payment_by_id`, `find_plan`, `plan_config`,
`plan_summary`, `find_user_by_id`, `grant_plan`, `end_plan`). The plan ids `pro-monthly` and
`pro-yearly` are there too, and the new `apple_*` names don't clash with Sign in with Apple
(`apple_keys`, `apple_verify_identity_token`).

1. **Apple's root certificate.** Nothing to do: `apple_iap.php` downloads
   `https://www.apple.com/certificateauthority/AppleRootCA-G3.cer` once and saves it as
   `api/AppleRootCA-G3.cer`. It can also be uploaded there by hand (DER or PEM). If it is
   missing and apple.com can't be reached, `apple_verify` answers 503, so the app keeps the
   purchase and sends it again later.
2. **`api/apple_iap.php`.** Copy [`docs/website/apple_iap.php`](website/apple_iap.php). Like the
   other private files since v69, it refuses to run when opened directly.
3. **`api/.htaccess`.** Add both files to the private list in `FilesMatch`:

   ```
   ...|payments\.php|apple_iap\.php|AppleRootCA-G3\.cer|composer\.(json|lock)|...
   ```
4. **`api/billing.php`:**

   ```php
   require __DIR__ . '/payments.php';
   require __DIR__ . '/apple_iap.php';
   ...
   switch ($action) {
       case 'apple_verify': apple_verify_action();
       case 'apple_notify': apple_notify_action();
   ```

   `json_out()` ends the request, as in the other cases. Add both actions to the comment at
   the top of the file. `apple_notify` is called by Apple's servers, which don't send the
   `X-Requested-With: NestiyApp` header, so (like `stripe_webhook`) it checks the method itself
   instead of using `require_method()`. The signature is what proves it comes from Apple.
5. **The table: schema v20.** In `api/lib.php`, change the marker in `ensure_schema()` from
   `nestiy_schema_v19_` to `nestiy_schema_v20_`, call `migrate_schema_v20($pdo);` after
   `migrate_schema_v19($pdo);`, and add:

   ```php
   // v20: App Store purchases from the Smart Office app (one row per Apple transaction).
   function migrate_schema_v20(PDO $pdo): void
   {
       if (is_sqlite($pdo)) {
           $pdo->exec('CREATE TABLE IF NOT EXISTS apple_transactions (transaction_id TEXT PRIMARY KEY,
               original_transaction_id TEXT NOT NULL, user_id INTEGER NOT NULL, product_id TEXT NOT NULL,
               environment TEXT NOT NULL, payment_id INTEGER NOT NULL, created_at INTEGER NOT NULL)');
           return;
       }
       $pdo->exec('CREATE TABLE IF NOT EXISTS apple_transactions (
           transaction_id VARCHAR(64) NOT NULL PRIMARY KEY, original_transaction_id VARCHAR(64) NOT NULL,
           user_id INT UNSIGNED NOT NULL, product_id VARCHAR(100) NOT NULL, environment VARCHAR(12) NOT NULL,
           payment_id INT UNSIGNED NOT NULL, created_at BIGINT NOT NULL, KEY idx_at_user (user_id)
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
   }
   ```

   If another migration takes v20 first, use the next free number.
6. **Admin page.** Show `apple` payments like Stripe and PayPal ones, with the App Store note.
   The plan ids `pro-monthly` and `pro-yearly` must stay. If they are renamed, update the
   product table in `apple_iap.php` and in the app (`lib/services/store_service.dart`).

## Testing

- **The JWS check.** `apple_verify_jws()` was tested against a generated certificate chain
  shaped like Apple's: a valid purchase, a tampered payload, the wrong root, another account,
  another app, and a refunded purchase all behave correctly.
- **On v69.** The steps above were applied to a local copy of v69 (SQLite) and tested over
  HTTP with that chain:
  - a purchase adds 12 months and records an `apple` payment (`App Store Sandbox`, S$98.98);
  - the same transaction sent again answers ok and adds nothing;
  - another account's purchase gives `apple_other_account`, and a bad one gives `apple_invalid`;
  - a `REFUND` notification without app headers marks the payment refunded and takes the
    time off again;
  - opening `apple_iap.php` directly is refused.

  With real data, check once with a Sandbox purchase from TestFlight.
- **End to end.** Install the app from TestFlight and sign in with a **Sandbox Apple Account**
  (App Store Connect → Users and Access → Sandbox). Buy 1 month and check:
  - the plan shows on the website and in the app;
  - a `payments` row with provider `apple` and the note `App Store Sandbox` exists;
  - sending the same transaction again doesn't add time twice.
