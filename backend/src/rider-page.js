// The rider page. It has no secrets in it: the rider types the rider token, which stays in that
// browser tab's session storage and is sent as a header, never in a URL.
// The script is its own file so a strict content security policy can ban inline script.
// The browser asks the rider for permission before the position is read, and the position is read
// only while this page is open and "Share my location" is on for an order.

export const riderHtml = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>YumLanka rider</title>
<style>
:root{color-scheme:dark light}
body{font-family:system-ui,sans-serif;margin:0;padding:16px;background:#0e0b0a;color:#f6efe9}
h1{font-size:20px;margin:0 0 12px}h2{font-size:16px;margin:24px 0 8px;color:#c9b8ab}
form{display:flex;gap:8px;max-width:420px}input{flex:1;padding:10px;border-radius:8px;border:1px solid #5b4b41;background:#1c1613;color:inherit}
button{padding:10px 14px;border-radius:999px;border:0;font-weight:700;cursor:pointer;background:#ff7a1a;color:#1a0d04}
button.quiet{background:#2c231e;color:#f6efe9}button:disabled{opacity:.45;cursor:not-allowed}
.order{border:1px solid #3a2e27;border-radius:14px;padding:12px;margin:10px 0;background:#17110e;max-width:720px}
.row{display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap}.muted{color:#a9998c;font-size:13px}
.chip{display:inline-block;padding:2px 10px;border-radius:999px;background:#1d3a24;font-size:12px;font-weight:700}
.actions{display:flex;gap:8px;margin-top:10px;flex-wrap:wrap}#message{min-height:20px;color:#ff9a9a}
</style></head><body>
<h1>YumLanka rider</h1>
<form id="login"><input id="token" type="password" placeholder="Rider token" autocomplete="off" required><button>Open</button></form>
<p id="message" role="status"></p>
<main id="board" hidden></main>
<p class="muted">Your position is shared only while this page is open with the screen on, only for the order you choose, and it stops when the order is delivered.</p>
<script src="/rider/app.js"></script>
</body></html>`;

export const riderScript = `'use strict';
const STORE = 'yumlanka-rider-token';
const SEND_EVERY_MS = 8000;
const $ = (id) => document.getElementById(id);
const sharing = new Map(); // order id -> { watchId, lastSent }
let timer;

const say = (text) => { $('message').textContent = text || ''; };
const token = () => sessionStorage.getItem(STORE);

async function api(path, options = {}) {
  const res = await fetch('/rider/api' + path, {
    ...options,
    headers: { Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
  });
  const body = await res.json().catch(() => ({}));
  if (res.status === 401) { sessionStorage.removeItem(STORE); stopAll(); stop(); throw new Error('The rider token was not accepted.'); }
  if (!res.ok) { const e = new Error(body.error || 'Something went wrong (' + res.status + ').'); e.status = res.status; throw e; }
  return body;
}

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function stopSharing(id) {
  const s = sharing.get(id);
  if (s) { navigator.geolocation.clearWatch(s.watchId); sharing.delete(id); }
}
function stopAll() { for (const id of [...sharing.keys()]) stopSharing(id); }

function startSharing(id) {
  if (!('geolocation' in navigator)) { say('This browser can not share a location.'); return; }
  say('');
  const watchId = navigator.geolocation.watchPosition(
    async (position) => {
      const s = sharing.get(id);
      if (!s || Date.now() - s.lastSent < SEND_EVERY_MS) return;
      s.lastSent = Date.now();
      try {
        await api('/orders/' + encodeURIComponent(id) + '/location', {
          method: 'POST',
          body: JSON.stringify({ lat: position.coords.latitude, lng: position.coords.longitude }),
        });
      } catch (e) {
        // The order was delivered or cancelled: stop reading the position.
        if (e.status === 409 || e.status === 404) { stopSharing(id); load(); }
        say(e.message);
      }
    },
    (error) => {
      stopSharing(id);
      say(error.code === 1 ? 'Location is blocked for this page. Allow it in the browser settings.' : 'Could not read your location. Try again.');
      load();
    },
    { enableHighAccuracy: true, maximumAge: 5000, timeout: 20000 },
  );
  sharing.set(id, { watchId, lastSent: 0 });
}

function card(order) {
  const box = el('div', undefined, 'order');
  const top = el('div', undefined, 'row');
  const on = sharing.has(order.id);
  top.append(el('strong', order.id + ' · ' + order.restaurantName), on ? el('span', 'Sharing', 'chip') : el('span', '', ''));
  const collect = order.paymentMethod === 'cash' ? 'Collect Rs ' + order.total.toLocaleString('en-US') + ' cash' : 'Paid online';
  box.append(top,
    el('div', order.customer.name + ' · ' + order.customer.phone, 'muted'),
    el('div', order.customer.address + ', ' + order.customer.city, 'muted'),
    el('div', collect, 'muted'));
  const actions = el('div', undefined, 'actions');
  const button = el('button', on ? 'Stop sharing' : 'Share my location', on ? 'quiet' : '');
  button.addEventListener('click', () => { on ? stopSharing(order.id) : startSharing(order.id); load(); });
  actions.append(button);
  box.append(actions);
  return box;
}

async function load() {
  try {
    const { orders } = await api('/orders');
    // An order that is no longer on the way must not keep reading the position.
    for (const id of [...sharing.keys()]) if (!orders.some((o) => o.id === id)) stopSharing(id);
    const board = $('board');
    board.replaceChildren(el('h2', 'On the way (' + orders.length + ')'),
      ...(orders.length ? orders.map(card) : [el('p', 'No orders are out for delivery right now.', 'muted')]));
    board.hidden = false;
    $('login').hidden = true;
  } catch (e) { say(e.message); }
}

function stop() { clearInterval(timer); $('board').hidden = true; $('login').hidden = false; }
function start() { clearInterval(timer); load(); timer = setInterval(load, 10000); }

$('login').addEventListener('submit', (event) => {
  event.preventDefault();
  sessionStorage.setItem(STORE, $('token').value.trim());
  $('token').value = '';
  say('');
  start();
});
if (token()) start();
`;
