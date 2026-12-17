# Order e-mails (prepared, off until you switch them on)

When a customer sends their basket, the site passes the order to this small
service, which e-mails, in this order:

- **the order to the shop** (teriiprint@outlook.com): customer, phone, e-mail,
  items, total. Replying to it writes straight to the customer. If you want,
  a copy of it also goes to a second inbox kept as an order archive
  (`ORDER_LOG_EMAIL`, e.g. teriiprint@gmail.com);
- then, only once Brevo has accepted the shop's e-mail, **an acknowledgement
  of receipt to the customer** (« Commande n° … bien reçue »), with the order
  number (TP-261215-K7QM), the items and the total. It says the order is not
  confirmed yet and that nothing was paid online. Replying to it writes to
  the shop. If the shop's e-mail fails, the customer gets nothing and the
  site offers to send the order by message instead.

**You confirm the order yourself**, once you accept it: reply to the order
e-mail (the reply goes to the customer). The e-mail includes a confirmation
text to copy, with the customer's first name, the order number and the total;
fill in the date and the pickup or delivery.

The site can't send e-mail itself (GitHub Pages only serves files), so the
service runs as a free **Cloudflare Worker** and sends through **Brevo**, a
French e-mail service (free plan: 300 e-mails a day, so about 150 orders a day).

Until `order_endpoint` is filled in `web/catalogue/settings.csv`, the site
keeps working as now: the order goes by message.

## What it checks

- Name (first and last, letters only), phone and e-mail, like the site.
- Every model, colour and quantity against the **published** catalogue: names
  and prices in the e-mails come from models.csv, never from the request.
  Hidden models are refused.
- Only your site may post orders (`ALLOWED_ORIGINS`), robots filling a hidden
  field are refused, and requests are size-limited. Rate limiting can be
  turned on in wrangler.toml.
- If the shop's e-mail can't be sent, the customer is told, and the site
  offers to send the order by message instead, so no order is lost.

Customer details go through Cloudflare and Brevo only to send the two
e-mails; the service keeps nothing (Brevo keeps a log of sent e-mails).

## Where the orders are recorded

- **Your inbox** is the order record: one e-mail per order, with its number
  (TP-261215-K7QM). With `ORDER_LOG_EMAIL` set, a second inbox keeps a copy
  of each one, untouched by your day-to-day replies.
- **Cloudflare's Workers Logs** (Workers & Pages > teriiprint-commandes >
  Logs) show each order's number, line count and total, and any e-mail that
  failed, for 7 days on the free plan. No customer details are logged.
- **Brevo** (Transactional > Logs) lists every e-mail sent, whether it was
  delivered, opened or bounced, with a preview of each. Brevo keeps them with
  no time limit unless you set one.

## Switch it on

First put the site on teriiprint.store (main README, « Your own domain »):
the service reads the catalogue there.

### 1. Brevo (free)

1. Create an account on brevo.com.
2. **Senders, domains > Domains**: add `teriiprint.store` and choose to
   authenticate it automatically (Brevo signs in to your DNS provider and adds
   its records), or copy the records it shows (Brevo code, DKIM, DMARC) into
   your DNS. Your orders and receipts are then sent from your own
   domain, which mail services trust far more.
3. **Senders**: add `commandes@teriiprint.store`, name « Terii Print ». If
   Brevo e-mails a code to that address, set up Email Routing first (below)
   so that it reaches your Outlook.
   Until the domain is authenticated, `teriiprint@outlook.com` works as the
   sender too, but Brevo then shows one of its own addresses instead (free
   addresses can't be authenticated).
4. **SMTP & API > API keys**: create a key and keep it for step 2.
   Brevo may need to activate transactional e-mails on a new account: if the
   first real test fails, ask their support.

### 2. Cloudflare Worker (free)

Easiest, in the browser:

1. Create an account on cloudflare.com, open **Workers & Pages > Create >
   Worker**, name it `teriiprint-commandes`, deploy the example.
2. **Edit code**: replace everything with the content of `worker.js`, then
   **Deploy**.
3. **Settings > Variables and Secrets**: add these as text variables

   | Name | Value |
   | --- | --- |
   | SHOP_EMAIL | teriiprint@outlook.com |
   | ORDER_LOG_EMAIL | teriiprint@gmail.com (optional, or leave it out) |
   | SENDER_EMAIL | commandes@teriiprint.store |
   | SENDER_NAME | Terii Print |
   | CATALOGUE_URL | https://teriiprint.store/catalogue/ |
   | ALLOWED_ORIGINS | https://teriiprint.store,https://www.teriiprint.store,https://terii-print.github.io |
   | DRY_RUN | 1 |

   and `BREVO_API_KEY` as a **Secret**, with the key from Brevo.
4. **Settings > Observability**: check that **Workers Logs** is on (it is
   for new Workers).

Or from this folder with Node installed (`wrangler.toml` already holds the
values above and turns the logs on): `npx wrangler login`,
`npx wrangler deploy`, `npx wrangler secret put BREVO_API_KEY`.

Open the Worker's address (`https://teriiprint-commandes.<account>.workers.dev/`)
in a browser: it should show `"ok":true`, `"dryRun":true` and `"brevoKey":true`.

### 3. Connect the site

1. In `web/catalogue/settings.csv`, put the Worker's address as the value of
   `order_endpoint`, then commit and push.
2. On the site, fill a basket and confirm: the button now reads « Valider la
   commande », then « Envoyer la commande ». In test mode the thank-you
   screen says « Mode test : aucun e-mail n'a été envoyé ».
3. When that works, set `DRY_RUN` to `0` and confirm a real order with your
   own e-mail address. Check that both e-mails arrive (look in Outlook's
   « Courrier indésirable » the first time and mark them as safe).

### 4. Recommended afterwards

- Turn on rate limiting (end of `wrangler.toml`, or Settings > Bindings in the
  dashboard) so nobody can send hundreds of orders.

### Receive e-mail at @teriiprint.store (free, with the domain's DNS on Cloudflare)

Cloudflare > teriiprint.store > **Email > Email Routing**: add
`commandes@teriiprint.store` (and, if you like, `contact@teriiprint.store`)
and forward it to teriiprint@outlook.com; click the link Cloudflare e-mails
to Outlook to confirm. Mail to those addresses then arrives in Outlook.
Cloudflare forwards only; you still reply from Outlook.

## Test it on your computer

```
node server/order-mailer/test.mjs        # the service's tests (no install)
node server/order-mailer/dev-server.mjs  # the service in test mode on http://localhost:8787/
```

With the dev server running, set `order_endpoint` to `http://localhost:8787/`
(don't commit that), run the site with `flutter run -d chrome --web-port 8080`,
and each confirmed order is printed in the dev server's window.
