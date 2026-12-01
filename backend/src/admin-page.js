// The kitchen page. It has no secrets in it: the person types the admin token, which stays in
// that browser tab's session storage and is sent as a header, never in a URL.
// The script is served as its own file so a strict content security policy can ban inline script.

export const adminHtml = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>YumLanka kitchen</title>
<style>
:root{color-scheme:dark light}
body{font-family:system-ui,sans-serif;margin:0;padding:16px;background:#0e0b0a;color:#f6efe9}
h1{font-size:20px;margin:0 0 12px}h2{font-size:16px;margin:24px 0 8px;color:#c9b8ab}
form{display:flex;gap:8px;max-width:420px}input{flex:1;padding:10px;border-radius:8px;border:1px solid #5b4b41;background:#1c1613;color:inherit}
button{padding:10px 14px;border-radius:999px;border:0;font-weight:700;cursor:pointer;background:#ff7a1a;color:#1a0d04}
button.quiet{background:#2c231e;color:#f6efe9}button.danger{background:#7a1d1d;color:#fff}button:disabled{opacity:.45;cursor:not-allowed}
.order{border:1px solid #3a2e27;border-radius:14px;padding:12px;margin:10px 0;background:#17110e;max-width:720px}
.row{display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap}.muted{color:#a9998c;font-size:13px}
.chip{display:inline-block;padding:2px 10px;border-radius:999px;background:#2c231e;font-size:12px;font-weight:700}
.actions{display:flex;gap:8px;margin-top:10px;flex-wrap:wrap}#message{min-height:20px;color:#ff9a9a}
</style></head><body>
<h1>YumLanka kitchen</h1>
<form id="login"><input id="token" type="password" placeholder="Admin token" autocomplete="off" required><button>Open</button></form>
<p id="message" role="status"></p>
<main id="board" hidden></main>
<script src="/admin/app.js"></script>
</body></html>`;

export const adminScript = `'use strict';
const STORE = 'yumlanka-admin-token';
const NEXT = { placed: ['preparing', 'Start preparing'], preparing: ['onTheWay', 'Send the rider out'], onTheWay: ['delivered', 'Mark delivered'] };
const LABEL = { placed: 'Placed', preparing: 'Preparing', onTheWay: 'On the way', delivered: 'Delivered', cancelled: 'Cancelled' };
const $ = (id) => document.getElementById(id);
let timer;

const say = (text) => { $('message').textContent = text || ''; };
const token = () => sessionStorage.getItem(STORE);

async function api(path, options = {}) {
  const res = await fetch('/admin/api' + path, {
    ...options,
    headers: { Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
  });
  const body = await res.json().catch(() => ({}));
  if (res.status === 401) { sessionStorage.removeItem(STORE); stop(); throw new Error('The admin token was not accepted.'); }
  if (!res.ok) throw new Error(body.error || 'Something went wrong (' + res.status + ').');
  return body;
}

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function card(order) {
  const box = el('div', undefined, 'order');
  const top = el('div', undefined, 'row');
  top.append(el('strong', order.id + ' · ' + order.restaurantName), el('span', LABEL[order.status] || order.status, 'chip'));
  const paid = order.paymentMethod === 'cash' ? 'Cash on delivery' : 'PayHere: ' + order.paymentStatus;
  box.append(top,
    el('div', order.lines.map((l) => l.qty + ' × ' + l.name).join(', ')),
    el('div', 'Rs ' + order.total.toLocaleString('en-US') + ' · ' + paid, 'muted'),
    el('div', order.customer.name + ' · ' + order.customer.phone + ' · ' + order.customer.address + ', ' + order.customer.city, 'muted'),
    el('div', 'Placed ' + new Date(order.placedAt).toLocaleString() + (order.scheduledFor ? ' · wanted at ' + new Date(order.scheduledFor).toLocaleTimeString() : ''), 'muted'));
  const next = NEXT[order.status];
  if (next) {
    const actions = el('div', undefined, 'actions');
    const waiting = order.paymentMethod === 'online' && order.paymentStatus !== 'paid';
    const go = el('button', waiting ? 'Waiting for payment' : next[1]);
    go.disabled = waiting;
    go.addEventListener('click', () => change(order, next[0], go));
    const cancel = el('button', 'Cancel order', 'danger');
    cancel.addEventListener('click', () => {
      const refund = order.paymentMethod === 'online' && order.paymentStatus === 'paid' ? ' It was paid online: refund it in PayHere yourself.' : '';
      if (confirm('Cancel order ' + order.id + '?' + refund)) change(order, 'cancelled', cancel);
    });
    actions.append(go, cancel);
    box.append(actions);
  }
  return box;
}

async function change(order, status, button) {
  button.disabled = true;
  say('');
  try { await api('/orders/' + encodeURIComponent(order.id) + '/status', { method: 'POST', body: JSON.stringify({ status, from: order.status }) }); }
  catch (e) { say(e.message); }
  await load();
}

async function load() {
  try {
    const { active, recent } = await api('/orders');
    const board = $('board');
    board.replaceChildren(el('h2', 'Active orders (' + active.length + ')'),
      ...(active.length ? active.map(card) : [el('p', 'Nothing to do right now.', 'muted')]),
      el('h2', 'Recently finished'), ...recent.map(card));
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
