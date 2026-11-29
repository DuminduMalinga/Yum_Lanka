// PayHere Checkout API, sandbox only.
// https://support.payhere.lk/api-&-mobile-sdk/checkout-api
import { createHash, timingSafeEqual } from 'node:crypto';

/** Fixed on purpose: this project must not be able to take real money. */
export const CHECKOUT_URL = 'https://sandbox.payhere.lk/pay/checkout';
export const CURRENCY = 'LKR';

const STATUS = { 2: 'paid', 0: 'pending', '-1': 'cancelled', '-2': 'failed', '-3': 'chargedback' };

const md5 = (text) => createHash('md5').update(text, 'utf8').digest('hex').toUpperCase();

/** Two decimals, no thousands separators: 1000 → "1000.00". */
export const formatAmount = (amount) => Number(amount).toFixed(2);

export function checkoutHash({ merchantId, merchantSecret }, orderId, amount) {
  return md5(merchantId + orderId + formatAmount(amount) + CURRENCY + md5(merchantSecret));
}

/** True only if the notification was signed with our merchant secret. */
export function isGenuineNotification({ merchantId, merchantSecret }, body) {
  const fields = ['merchant_id', 'order_id', 'payhere_amount', 'payhere_currency', 'status_code', 'md5sig'];
  if (!fields.every((name) => typeof body?.[name] === 'string')) return false;
  if (body.merchant_id !== merchantId) return false;
  const expected = Buffer.from(md5(
    body.merchant_id + body.order_id + body.payhere_amount + body.payhere_currency + body.status_code + md5(merchantSecret),
  ));
  const received = Buffer.from(body.md5sig);
  return expected.length === received.length && timingSafeEqual(expected, received);
}

export const paymentStatusFor = (statusCode) => STATUS[statusCode] ?? null;

/** Returns the PayHere settings, or null while any of them is missing. */
export function payhereConfig(env) {
  const merchantId = env.PAYHERE_MERCHANT_ID?.trim();
  const merchantSecret = env.PAYHERE_MERCHANT_SECRET?.trim();
  const publicUrl = env.PUBLIC_URL?.trim().replace(/\/+$/, '');
  return merchantId && merchantSecret && publicUrl ? { merchantId, merchantSecret, publicUrl } : null;
}

const escapeHtml = (value) =>
  String(value).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

export const page = (title, body) => `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)}</title>
<style>body{font-family:system-ui,sans-serif;background:#0e0b0a;color:#f6efe9;display:grid;place-items:center;min-height:90vh;margin:0;padding:24px;text-align:center}
button{background:#ff7a1a;color:#1a0d04;border:0;border-radius:999px;padding:14px 28px;font-size:16px;font-weight:700}</style>
</head><body><main>${body}</main></body></html>`;

/** A page that posts the signed order to PayHere. Card details are typed on PayHere's site only. */
export function checkoutPage(config, order, payKey) {
  const [firstName, ...rest] = order.customer.name.split(/\s+/);
  const fields = {
    merchant_id: config.merchantId,
    return_url: `${config.publicUrl}/pay/return`,
    cancel_url: `${config.publicUrl}/pay/cancel`,
    notify_url: `${config.publicUrl}/payhere/notify`,
    order_id: order.id,
    items: `YumLanka order ${order.id}`,
    currency: CURRENCY,
    amount: formatAmount(order.total),
    first_name: firstName,
    last_name: rest.join(' ') || firstName,
    email: order.customer.email,
    phone: order.customer.phone,
    address: order.customer.address,
    city: order.customer.city,
    country: 'Sri Lanka',
    hash: checkoutHash(config, order.id, order.total),
  };
  const inputs = Object.entries(fields)
    .map(([name, value]) => `<input type="hidden" name="${name}" value="${escapeHtml(value)}">`)
    .join('\n');
  return page('YumLanka payment', `
<h1>YumLanka</h1>
<p>Order ${escapeHtml(order.id)} · LKR ${formatAmount(order.total)}</p>
<p>PayHere sandbox: use PayHere's test cards. No real money moves.</p>
<form method="post" action="${CHECKOUT_URL}">
${inputs}
<button type="submit">Continue to PayHere</button>
</form>`);
}
