# PayHere sandbox setup

Online payment uses PayHere's **sandbox**. No real money moves. The sandbox address is fixed in `backend/src/payhere.js`.

## How a payment works

1. The app sends dish ids and quantities. The server prices the order and saves it as **pending**.
2. The app opens the server's `/pay/…` page, which sends a signed form to PayHere.
3. You type a test card on PayHere's page. The app and the server never see card details.
4. PayHere's servers call `/payhere/notify`. The server checks the signature, currency and amount, then marks the order **paid**.
5. The app, which checks every few seconds, shows the order as placed and empties the cart.

Returning from PayHere doesn't prove payment, so only step 4 can mark an order paid.

## What you need to set up

### 1. A public `https` address for your API
PayHere can't call `localhost`. For testing, a tunnel such as [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) or [ngrok](https://ngrok.com/) gives your local API a public address. Hosting the API (for example on Render) works too.

While a tunnel is running, **anyone with the address can reach your API**, including placing test orders. Stop it when you finish.

A tunnel address that changes on every run has to be registered again, so use one that stays the same.

> **Lesson learned.** PayHere only accepts a root domain (`example.com`) and checks that checkout requests come from exactly that host. A subdomain such as `api.example.com` or a free tunnel address is answered with "Unauthorized payment request", even with the right secret. Each registered domain also has its own merchant secret. Serve the pay page from the registered root domain itself.

### 2. Register the domain in PayHere
In your sandbox account: **Integrations → Add Domain/App**, enter the domain of your public address, and request approval. PayHere says this can take up to 24 hours. Then copy the **Merchant Secret** shown for that domain, and your **Merchant ID**.

### 3. Fill in `backend/.env`
```
PAYHERE_MERCHANT_ID=your sandbox merchant id
PAYHERE_MERCHANT_SECRET=the secret for that domain
PUBLIC_URL=https://your-public-address
```
Paste these only into `.env`, which Git ignores. Don't put them in the app, a commit or a chat.

### 4. Run
```
npm --prefix backend run db:tables
npm --prefix backend start
```
The server should print `PayHere sandbox: on`. Then start the app with `--dart-define=API_URL=…` (see [README.md](README.md)).

## Test cards

Use any name, CVV and future expiry date. These numbers are from [PayHere's sandbox page](https://support.payhere.lk/sandbox-and-testing):

| Result | Visa |
|---|---|
| Success | 4916217501611292 |
| Insufficient funds | 4024007194349121 |
| Limit exceeded | 4929119799365646 |
| Do not honor | 4929768900837248 |
| Network error | 4024007120869333 |

## If something goes wrong

| Problem | Check |
|---|---|
| "Online payment isn't set up on the server yet" | All three settings are in `.env`, and the server was restarted |
| PayHere says "Unauthorized payment request" | `PUBLIC_URL` uses the registered domain, the secret belongs to that domain, and the Merchant ID is correct |
| Paid on PayHere but the app still says pending | PayHere can't reach `PUBLIC_URL/payhere/notify`. Check that the tunnel is running |

Reference: [PayHere Checkout API](https://support.payhere.lk/api-&-mobile-sdk/checkout-api).

## Current limits

- An order can be read or paid by the account that placed it, or with the order token saved on the device that placed it.
- There is no rate limiting, so don't leave the API public.
- Delivery progress is still simulated in the app.
