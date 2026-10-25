<?php
// Nestiy — App Store In-App Purchase for the Smart Office app (reference code for the website team).
//
// The iPhone / iPad app sells the same Pro plans as the website, as App Store
// "non-renewing subscriptions" (a fixed time of Pro that never renews by itself):
//
//   website plan id   App Store product id
//   pro-monthly       com.nestiy.smartoffice.pro.1month
//   pro-yearly        com.nestiy.smartoffice.pro.12months
//
// After a purchase the app POSTs the App Store's signed transaction (a JWS) to
//   billing.php?action=apple_verify  {signedTransaction, productId, transactionId}
// and only finishes the purchase with Apple once this answers ok, so a purchase
// is never lost: if this fails, the app sends it again later (same transaction).
// Apple also calls
//   billing.php?action=apple_notify  {signedPayload}
// (App Store Server Notifications V2) for refunds.
//
// Needs: Apple's root certificate (api/AppleRootCA-G3.cer, fetched automatically if missing)
// and the apple_transactions table (migrate_schema_v20, see docs/website-apple-iap.md).

declare(strict_types=1);

// Private: refuses to run when opened directly, even if the web server lets the file through
// (api/.htaccess is the main guard).
if (realpath((string)($_SERVER['SCRIPT_FILENAME'] ?? '')) === __FILE__) {
    http_response_code(403);
    header('Content-Type: text/plain; charset=utf-8');
    exit("Forbidden: this file is private.\n");
}

const APPLE_BUNDLE_ID = 'com.nestiy.smartoffice';
// The products' type in App Store Connect: Non-Renewing Subscription (recommended for a
// fixed time of Pro) or Consumable; both buy the same fixed time and never renew.
const APPLE_PRODUCT_TYPES = ['Non-Renewing Subscription', 'Consumable'];
const APPLE_PRODUCTS = [
    'com.nestiy.smartoffice.pro.1month' => 'pro-monthly',
    'com.nestiy.smartoffice.pro.12months' => 'pro-yearly',
];

/* ---------------- verifying Apple's signed data (JWS, ES256, x5c chain) ---------------- */

function apple_b64url(string $s): string
{
    $s = strtr($s, '-_', '+/');
    $d = base64_decode($s . str_repeat('=', (4 - strlen($s) % 4) % 4), true);
    if ($d === false) throw new RuntimeException('Bad base64.');
    return $d;
}

function apple_der_to_pem(string $der): string
{
    return "-----BEGIN CERTIFICATE-----\n" . chunk_split(base64_encode($der), 64, "\n") . "-----END CERTIFICATE-----\n";
}

// ES256 signatures in a JWS are r||s (64 bytes); openssl wants DER.
function apple_raw_sig_to_der(string $raw): string
{
    if (strlen($raw) !== 64) throw new RuntimeException('Bad signature length.');
    $int = function (string $x): string {
        $x = ltrim($x, "\x00");
        if ($x === '' || ord($x[0]) & 0x80) $x = "\x00" . $x;
        return "\x02" . chr(strlen($x)) . $x;
    };
    $seq = $int(substr($raw, 0, 32)) . $int(substr($raw, 32));
    return "\x30" . chr(strlen($seq)) . $seq;
}

/**
 * Checks a JWS from Apple and returns its payload.
 *  - the chain in the header (x5c: leaf, intermediate, root) must end in Apple's root
 *    certificate ($rootDer, the downloaded AppleRootCA-G3.cer) and each certificate must
 *    be signed by the next one;
 *  - the leaf and intermediate must carry Apple's marker extensions;
 *  - the signature must be the leaf's (ES256).
 * $markers lets tests use their own OIDs; leave it for real use.
 */
function apple_verify_jws(string $jws, string $rootDer, array $markers = ['1.2.840.113635.100.6.11.1', '1.2.840.113635.100.6.2.1']): array
{
    $parts = explode('.', $jws);
    if (count($parts) !== 3) throw new RuntimeException('Not a JWS.');
    [$h64, $p64, $s64] = $parts;
    $header = json_decode(apple_b64url($h64), true);
    if (!is_array($header) || ($header['alg'] ?? '') !== 'ES256') throw new RuntimeException('Unexpected JWS algorithm.');
    $x5c = $header['x5c'] ?? null;
    if (!is_array($x5c) || count($x5c) !== 3) throw new RuntimeException('Missing certificate chain.');
    $der = array_map(fn($c) => base64_decode((string)$c, true) ?: '', $x5c);
    if (!hash_equals($rootDer, $der[2])) throw new RuntimeException('Not signed by Apple.');
    $leaf = apple_der_to_pem($der[0]);
    $inter = apple_der_to_pem($der[1]);
    $root = apple_der_to_pem($der[2]);
    if (openssl_x509_verify($inter, openssl_pkey_get_public($root)) !== 1) throw new RuntimeException('Bad intermediate certificate.');
    if (openssl_x509_verify($leaf, openssl_pkey_get_public($inter)) !== 1) throw new RuntimeException('Bad signing certificate.');
    foreach ([[$leaf, $markers[0]], [$inter, $markers[1]]] as [$pem, $oid]) {
        $info = openssl_x509_parse($pem, false);
        if (!$info || time() < (int)$info['validFrom_time_t'] - 300 || time() > (int)$info['validTo_time_t'] + 300) {
            throw new RuntimeException('Certificate out of date.');
        }
        if (!array_key_exists($oid, $info['extensions'] ?? [])) throw new RuntimeException('Not an App Store certificate.');
    }
    $ok = openssl_verify($h64 . '.' . $p64, apple_raw_sig_to_der(apple_b64url($s64)), openssl_pkey_get_public($leaf), OPENSSL_ALGO_SHA256);
    if ($ok !== 1) throw new RuntimeException('Bad signature.');
    $payload = json_decode(apple_b64url($p64), true);
    if (!is_array($payload)) throw new RuntimeException('Bad payload.');
    return $payload;
}

// Apple's root certificate (Apple Root CA - G3). Kept in api/AppleRootCA-G3.cer; if the file
// isn't there, it is downloaded once from apple.com (over HTTPS) and saved there.
// A server problem here answers 503, not apple_invalid, so the app keeps the purchase and
// sends it again later.
function apple_root_der(): string
{
    static $der = null;
    if ($der !== null) return $der;
    $file = getenv('NESTIY_APPLE_ROOT') ?: __DIR__ . '/AppleRootCA-G3.cer'; // env: local testing only
    $raw = is_file($file) ? (string)file_get_contents($file) : '';
    if ($raw === '') {
        $ch = curl_init('https://www.apple.com/certificateauthority/AppleRootCA-G3.cer');
        curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 12, CURLOPT_CONNECTTIMEOUT => 8, CURLOPT_FOLLOWLOCATION => true]);
        $raw = (string)curl_exec($ch);
        $err = curl_error($ch);
        curl_close($ch);
        if ($raw === '') error_log('[nestiy-iap] Apple root certificate download: ' . $err);
    }
    if (str_starts_with(ltrim($raw), '-----BEGIN')) { // saved as PEM text instead of Apple's DER file
        $raw = (string)base64_decode(preg_replace('/-----[^-]+-----|\s/', '', $raw));
    }
    $info = $raw === '' ? false : openssl_x509_parse(apple_der_to_pem($raw), false);
    $pem = $raw === '' ? '' : apple_der_to_pem($raw);
    $ok = $info
        && ($info['subject']['commonName'] ?? '') === 'Apple Root CA - G3'
        && ($info['subject']['organizationName'] ?? '') === 'Apple Inc.'
        && ($info['issuer'] ?? null) == ($info['subject'] ?? null)
        && openssl_x509_verify($pem, openssl_pkey_get_public($pem)) === 1;
    if (!$ok) {
        error_log('[nestiy-iap] Apple root certificate missing or not valid: ' . $file);
        fail('Nestiy could not check App Store purchases right now. Please try again later.', 503);
    }
    if (!is_file($file)) @file_put_contents($file, $raw);
    return $der = $raw;
}

// The app sends this as appAccountToken: the same for the same account, so a
// purchase can only be added to the account that made it.
function apple_account_token(int $userId): string
{
    $h = sha1('nestiy-user:' . $userId);
    return substr($h, 0, 8) . '-' . substr($h, 8, 4) . '-' . substr($h, 12, 4) . '-' . substr($h, 16, 4) . '-' . substr($h, 20, 12);
}

/**
 * Checks a verified transaction payload against the account and our products.
 * Returns the website plan id; throws with a message for the person otherwise.
 */
function apple_check_transaction(array $tx, int $userId): string
{
    if (($tx['bundleId'] ?? '') !== APPLE_BUNDLE_ID) throw new RuntimeException('This purchase is for another app.');
    $planId = APPLE_PRODUCTS[(string)($tx['productId'] ?? '')] ?? null;
    if ($planId === null) throw new RuntimeException('Unknown App Store product.');
    if (!in_array($tx['type'] ?? '', APPLE_PRODUCT_TYPES, true)) {
        throw new RuntimeException('Unexpected App Store product type (' . (string)($tx['type'] ?? 'none') . ').');
    }
    if (!empty($tx['revocationDate'])) throw new RuntimeException('This purchase was refunded.');
    if (!in_array($tx['environment'] ?? '', ['Production', 'Sandbox'], true)) throw new RuntimeException('Unknown App Store environment.');
    if (strtolower((string)($tx['appAccountToken'] ?? '')) !== apple_account_token($userId)) {
        throw new RuntimeException('This purchase was made with another Nestiy account.');
    }
    return $planId;
}

/* ---------------- billing.php actions ---------------- */
// In billing.php, add (and require __DIR__ . '/apple_iap.php'):
//
//   case 'apple_verify': apple_verify_action();
//   case 'apple_notify': apple_notify_action();

function apple_fail(string $message, string $code, int $status = 400): void
{
    json_out(['ok' => false, 'error' => $message, 'code' => $code], $status);
}

function apple_verify_action(): void
{
    require_method('POST');
    $u = require_user();
    $b = body();
    try {
        $tx = apple_verify_jws((string)($b['signedTransaction'] ?? ''), apple_root_der());
        $planId = apple_check_transaction($tx, (int)$u['id']);
    } catch (RuntimeException $e) {
        // codes the app treats as final: 'apple_invalid', 'apple_other_account'
        $other = str_contains($e->getMessage(), 'another Nestiy account');
        apple_fail($e->getMessage(), $other ? 'apple_other_account' : 'apple_invalid', $other ? 409 : 400);
        return;
    }
    $txId = (string)$tx['transactionId'];
    $pdo = db();
    $st = $pdo->prepare('SELECT user_id, payment_id FROM apple_transactions WHERE transaction_id = ?');
    $st->execute([$txId]);
    $seen = $st->fetch(PDO::FETCH_ASSOC);
    if ($seen) {
        // sent again (e.g. the app retried): only finish it if the last try stopped halfway
        if ((int)$seen['user_id'] !== (int)$u['id']) apple_fail('This purchase was made with another Nestiy account.', 'apple_other_account', 409);
        $pay = payment_by_id((int)$seen['payment_id']);
        if ($pay && $pay['status'] === 'pending') fulfill_payment($pay);
        json_out(['ok' => true, 'plan' => plan_summary(find_user_by_id((int)$u['id']))]);
    }
    $plan = find_plan($planId);
    if (!$plan) fail('That plan is not available.', 500); // the app keeps the purchase and tries again
    $pdo->beginTransaction();
    try {
        $pay = create_payment($u, $plan, (string)($tx['currency'] ?? plan_config()['currency']), 'apple');
        // what Apple charged (price is in thousandths of the currency unit)
        if (isset($tx['price'])) {
            $pdo->prepare('UPDATE payments SET amount_cents = ?, provider_ref = ?, note = ? WHERE id = ?')
                ->execute([(int)round(((int)$tx['price']) / 10), $txId, 'App Store ' . $tx['environment'], $pay['id']]);
        } else {
            $pdo->prepare('UPDATE payments SET provider_ref = ?, note = ? WHERE id = ?')->execute([$txId, 'App Store ' . $tx['environment'], $pay['id']]);
        }
        $pdo->prepare('INSERT INTO apple_transactions (transaction_id, original_transaction_id, user_id, product_id, environment, payment_id, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
            ->execute([$txId, (string)($tx['originalTransactionId'] ?? $txId), $u['id'], $tx['productId'], $tx['environment'], $pay['id'], time()]);
        $pdo->commit();
    } catch (Throwable $e) {
        $pdo->rollBack();
        throw $e;
    }
    fulfill_payment(payment_by_id((int)$pay['id'])); // extends the plan, sends the receipt email
    json_out(['ok' => true, 'plan' => plan_summary(find_user_by_id((int)$u['id']))]);
}

// App Store Server Notifications V2 (set the URL in App Store Connect → App Information).
// A refund takes the bought time off the account again.
function apple_notify_action(): void
{
    // Called by Apple's servers (no app headers, so not require_method): the JWS signature is the check.
    if ($_SERVER['REQUEST_METHOD'] !== 'POST') fail('Method not allowed.', 405);
    try {
        $n = apple_verify_jws((string)(body()['signedPayload'] ?? ''), apple_root_der());
        if (!in_array($n['notificationType'] ?? '', ['REFUND', 'REVOKE'], true)) json_out(['ok' => true]);
        $tx = apple_verify_jws((string)($n['data']['signedTransactionInfo'] ?? ''), apple_root_der());
    } catch (RuntimeException $e) {
        fail($e->getMessage());
        return;
    }
    $st = db()->prepare('SELECT * FROM apple_transactions WHERE transaction_id = ?');
    $st->execute([(string)($tx['transactionId'] ?? '')]);
    $row = $st->fetch(PDO::FETCH_ASSOC);
    if ($row) {
        $pay = payment_by_id((int)$row['payment_id']);
        $done = db()->prepare("UPDATE payments SET status = 'refunded' WHERE id = ? AND status = 'paid'");
        $done->execute([$row['payment_id']]);
        if ($pay && $done->rowCount() === 1) {
            $u = find_user_by_id((int)$row['user_id']);
            $exp = (int)($u['plan_expires_at'] ?? 0);
            if ($u && $exp > time()) {
                $back = (new DateTimeImmutable('@' . $exp))->modify('-' . max(1, (int)$pay['months']) . ' months')->getTimestamp();
                if ($back <= time()) end_plan((int)$u['id']);
                else db()->prepare('UPDATE users SET plan_expires_at = ? WHERE id = ?')->execute([$back, $u['id']]);
            }
        }
    }
    json_out(['ok' => true]);
}
