// The Terms of use and Privacy policy pages. App stores need public addresses for both, and the
// app opens them from the login screen and the About dialog. Plain pages with no scripts.
import express from 'express';

const escapeHtml = (text) => text.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/** Only a plausible address is shown. Set it with SUPPORT_EMAIL; nothing personal is written in the code. */
export const validSupportEmail = (value) => typeof value === 'string' && /^[^@\s<>"']+@[^@\s<>"']+\.[^@\s<>"']+$/.test(value) && value.length <= 100;

function page(title, body) {
  return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title} · YumLanka</title>
<style>body{font:16px/1.6 system-ui,sans-serif;max-width:720px;margin:0 auto;padding:24px 20px 64px;color:#1d1815;background:#fffaf5}
h1{font-size:28px;margin:.2em 0}h2{font-size:19px;margin:1.6em 0 .3em}a{color:#c2570a}.note{background:#fff0e0;padding:12px 14px;border-radius:10px}
@media(prefers-color-scheme:dark){body{color:#f3ebe4;background:#120e0c}.note{background:#2a1c12}a{color:#ff9a4d}}</style></head>
<body>${body}<p><small>Last updated: December 2026</small></p></body></html>`;
}

function contact(supportEmail) {
  return supportEmail
    ? `You can contact us at <a href="mailto:${escapeHtml(supportEmail)}">${escapeHtml(supportEmail)}</a>.`
    : 'You can reach the operator of the app through the app store listing or the website you got it from.';
}

export function termsHtml(supportEmail) {
  return page('Terms of use', `
<h1>Terms of use</h1>
<p class="note">YumLanka is still being tested. While it is, the restaurants, menus, prices and ratings in the app are sample data, and an order may not be fulfilled.</p>
<h2>Using YumLanka</h2>
<p>YumLanka lets you browse kitchens in Sri Lanka, order food for delivery, and follow your order. You must be old enough to enter a contract where you live, and give true details. Keep your password private: you are responsible for what happens under your account.</p>
<h2>Orders and prices</h2>
<p>The prices, delivery fee, service fee and any discount are worked out by our server and shown before you place an order. A kitchen delivers within its own district and may set a minimum order. An order is a request to the kitchen; it is accepted when the kitchen starts preparing it.</p>
<h2>Cancelling</h2>
<p>You can cancel in the app until the kitchen starts on your order. After that, or if you already paid online, call the restaurant.</p>
<h2>Payment</h2>
<p>You can pay the rider in cash, or online through PayHere. PayHere handles your card details; we never see or store them. Online payments are currently made in PayHere's test mode, where no real money moves.</p>
<h2>Acceptable use</h2>
<p>Do not misuse the app: no automated ordering, probing for weaknesses, or placing orders you do not mean to take. We may suspend an account that does.</p>
<h2>Our responsibility</h2>
<p>We do our best to keep the app available and accurate, but we cannot promise it will always work, and we are not responsible for how a restaurant prepares or delivers food. Nothing here limits rights you have under Sri Lankan law.</p>
<h2>Changes and law</h2>
<p>We may update these terms and will update the date below. They are governed by the laws of Sri Lanka.</p>
<h2>Contact</h2>
<p>${contact(supportEmail)} See also the <a href="/privacy">Privacy policy</a>.</p>`);
}

export function privacyHtml(supportEmail) {
  return page('Privacy policy', `
<h1>Privacy policy</h1>
<p class="note">This explains what YumLanka keeps about you and why. The restaurants and menus in the app are currently sample data.</p>
<h2>What we keep</h2>
<ul>
<li><b>Your account:</b> name, email address, phone number and a scrambled (hashed) password. If you use Google sign-in we receive your name and email address from Google, never your Google password.</li>
<li><b>Your saved data:</b> delivery addresses and favorite restaurants.</li>
<li><b>Your orders:</b> what you ordered, the amounts, the delivery address, the payment method, and the order's status.</li>
<li><b>Codes and sessions:</b> the emailed codes for resetting a password or confirming your email, and the tokens that keep you signed in. Only hashes of these are stored.</li>
<li><b>Your location (only if you allow it):</b> after you log in the app can ask your phone for your location once, to pick your district. It is read only while you use the app, it is not tracked in the background, and it is not sent to or stored on our server. You can say no, or change your mind in your phone's settings.</li>
<li><b>Rider location (only for riders, only if they allow it):</b> while an order is on the way, the rider's phone can share its position so you can see it on the tracking map. Only the last position is kept, it is shown only to the person who placed that order, and it is erased as soon as the order is delivered or cancelled.</li>
<li><b>Technical data:</b> your network address is used briefly to slow down repeated sign-in attempts, and our hosting providers keep ordinary server logs.</li>
</ul>
<h2>Why</h2>
<p>To create your account, take and deliver your orders, send you the codes you ask for, and keep the service secure. We do not sell your data or use it for advertising.</p>
<h2>Who else sees it</h2>
<ul>
<li>The <b>restaurant</b> you order from gets your name, phone number, delivery address and order, so it can prepare and deliver it.</li>
<li><b>Service providers</b> that run the app for us: Neon (database), Vercel (hosting), Resend (sending email), Google (sign-in) and PayHere (online payments; it handles your card details itself).</li>
</ul>
<h2>Keeping and deleting</h2>
<p>We keep your account data until you delete your account. In the app, open <b>Profile</b> and choose <b>Delete account</b>. That removes your account, addresses, favorites and sessions, and erases your name, phone number, email and address from your past orders. We keep the orders themselves, without your details, for the restaurant's and our records.</p>
<h2>Your choices</h2>
<p>You can see and change your phone number in the app, and delete your account at any time. For anything else about your data, contact us.</p>
<h2>Children</h2>
<p>YumLanka is not meant for children under 13, and we do not knowingly collect their data.</p>
<h2>Changes</h2>
<p>If we change this policy we will update the date below.</p>
<h2>Contact</h2>
<p>${contact(supportEmail)} See also the <a href="/terms">Terms of use</a>.</p>`);
}

export function legalRoutes({ supportEmail = null } = {}) {
  const router = express.Router();
  const serve = (html) => (req, res) => {
    res
      .set({ 'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'", 'Cache-Control': 'public, max-age=300' })
      .type('html')
      .send(html);
  };
  router.get('/terms', serve(termsHtml(supportEmail)));
  router.get('/privacy', serve(privacyHtml(supportEmail)));
  return router;
}
