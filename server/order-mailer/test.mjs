// Tests for the order e-mail service, with the real catalogue files and a
// fake Brevo. Run: node server/order-mailer/test.mjs (no install needed).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import worker, { _test } from './worker.js';

const catalogueDir = fileURLToPath(new URL('../../web/catalogue/', import.meta.url));
const CATALOGUE_URL = 'https://example.github.io/site/catalogue/';
const ORIGIN = 'https://example.github.io';
let brevoCalls = [];
let brevoStatus = [201, 201];

globalThis.fetch = async (url, init) => {
  url = String(url);
  if (url.startsWith(CATALOGUE_URL)) {
    try {
      return new Response(readFileSync(catalogueDir + url.slice(CATALOGUE_URL.length)), { status: 200 });
    } catch {
      return new Response('not found', { status: 404 });
    }
  }
  if (url === 'https://api.brevo.com/v3/smtp/email') {
    brevoCalls.push({ headers: init.headers, body: JSON.parse(init.body) });
    return new Response('{"messageId":"x"}', { status: brevoStatus[brevoCalls.length - 1] ?? 201 });
  }
  throw new Error('unexpected fetch ' + url);
};

const env = (extra = {}) => ({
  SHOP_EMAIL: 'teriiprint@outlook.com',
  SENDER_EMAIL: 'teriiprint@outlook.com',
  SENDER_NAME: 'Terii Print',
  CATALOGUE_URL,
  ALLOWED_ORIGINS: ORIGIN,
  ...extra,
});

const order = (over = {}) => ({
  version: 1,
  website: '',
  customer: { name: 'Teva Tetuanui', phone: '87 12 34 56', email: 'teva@mail.pf' },
  items: [
    { id: 'flexi-rex', colour: 'orange', qty: 2 },
    { id: 'pineapple', colour: null, qty: 1 },
  ],
  ...over,
});

async function post(body, e = env(), origin = ORIGIN) {
  const r = await worker.fetch(new Request('https://orders.example/', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: origin },
    body: JSON.stringify(body),
  }), e);
  return { status: r.status, data: await r.json(), headers: r.headers };
}

let passed = 0;
async function test(name, fn) {
  brevoCalls = [];
  brevoStatus = [201, 201];
  await fn();
  passed++;
  console.log('ok -', name);
}

await test('dry run: prices from the catalogue, both e-mails written', async () => {
  const { status, data } = await post(order(), env({ DRY_RUN: '1' }));
  assert.equal(status, 200);
  assert.equal(data.ok, true);
  assert.match(data.order, /^TP-\d{6}-[2-9A-Z]{4}$/);
  assert.equal(data.total, 2800);
  assert.equal(brevoCalls.length, 0);
  const [shop, customer] = data.emails;
  assert.equal(shop.to, 'teriiprint@outlook.com');
  assert.equal(shop.replyTo, 'teva@mail.pf');
  assert.match(shop.subject, /^Commande TP-.* – Teva Tetuanui – 2 800 frs$/);
  assert.match(shop.text, /2 × T-rex articulé \(Orange\) : 2 000 frs/);
  assert.match(shop.text, /1 × Porte-clés ananas \(Jaune \+ Vert\) : 800 frs/);
  assert.equal(customer.to, 'teva@mail.pf');
  assert.equal(customer.replyTo, 'teriiprint@outlook.com');
  assert.match(customer.html, /Ia ora na Teva,/);
  assert.match(customer.html, /moins de 3&nbsp;ans/);
  assert.match(customer.html, /Terii Photo, face au marché de Papeete/);
});

await test('a changed price in the request is ignored', async () => {
  const { data } = await post(order({ items: [{ id: 'flexi-rex', colour: 'vert', qty: 1, price: 1 }] }), env({ DRY_RUN: '1' }));
  assert.equal(data.total, 1000);
});

await test('sends the shop e-mail then the receipt through Brevo', async () => {
  const { status, data } = await post(order(), env({ BREVO_API_KEY: 'k' }));
  assert.equal(status, 200);
  assert.equal(data.receipt, true);
  assert.equal(brevoCalls.length, 2);
  assert.equal(brevoCalls[0].headers['api-key'], 'k');
  assert.deepEqual(brevoCalls[0].body.to, [{ email: 'teriiprint@outlook.com', name: 'Terii Print' }]);
  assert.deepEqual(brevoCalls[0].body.sender, { name: 'Terii Print', email: 'teriiprint@outlook.com' });
  assert.equal(brevoCalls[1].body.to[0].email, 'teva@mail.pf');
  assert.ok(brevoCalls[1].body.htmlContent.includes(data.order));
  assert.equal(brevoCalls[1].body.textContent, undefined);
});

await test('ORDER_LOG_EMAIL: the shop e-mail also goes to the archive address', async () => {
  const { status } = await post(order(), env({ BREVO_API_KEY: 'k', ORDER_LOG_EMAIL: 'teriiprint@gmail.com' }));
  assert.equal(status, 200);
  assert.deepEqual(brevoCalls[0].body.to.map((t) => t.email), ['teriiprint@outlook.com', 'teriiprint@gmail.com']);
  assert.equal(brevoCalls[0].body.replyTo.email, 'teva@mail.pf');
  // The customer still replies to the shop address, and gets no copy to the archive.
  assert.deepEqual(brevoCalls[1].body.to.map((t) => t.email), ['teva@mail.pf']);
  assert.equal(brevoCalls[1].body.replyTo.email, 'teriiprint@outlook.com');
  const e = env({ ORDER_LOG_EMAIL: ' TeriiPrint@Outlook.com , not-an-address, teriiprint@gmail.com,teriiprint@gmail.com ' });
  assert.deepEqual(_test.logRecipients(e), ['teriiprint@gmail.com']);
  assert.deepEqual(_test.logRecipients(env()), []);
});

await test('shop e-mail failing: error, so the site falls back to a message', async () => {
  brevoStatus = [500];
  const { status, data } = await post(order(), env({ BREVO_API_KEY: 'k' }));
  assert.equal(status, 502);
  assert.equal(data.ok, false);
  assert.equal(brevoCalls.length, 1);
});

await test('wording: the customer gets a receipt, the shop a confirmation to send', async () => {
  const { status, data } = await post(order(), env({ BREVO_API_KEY: 'k' }));
  assert.equal(status, 200);
  const [shop, customer] = brevoCalls.map((c) => c.body);
  assert.ok(customer.subject.startsWith(`Commande n° ${data.order} bien reçue`));
  assert.ok(customer.htmlContent.includes('pas encore confirmée'));
  assert.ok(customer.htmlContent.includes('accusé de réception'));
  assert.ok(!/confirme la réception|e-mail de confirmation/.test(customer.htmlContent));
  assert.ok(shop.htmlContent.includes('Pour accepter la commande'));
  assert.ok(shop.htmlContent.includes(`Votre commande n° ${data.order} est confirmée.`));
});

await test('receipt failing: order still accepted', async () => {
  brevoStatus = [201, 400];
  const { status, data } = await post(order(), env({ BREVO_API_KEY: 'k' }));
  assert.equal(status, 200);
  assert.equal(data.receipt, false);
});

await test('no Brevo key and no dry run: not configured', async () => {
  const { status, data } = await post(order());
  assert.equal(status, 503);
  assert.equal(data.error, 'config');
});

await test('wrong details are refused', async () => {
  for (const customer of [
    { name: 'Teva', phone: '87 12 34 56', email: 'teva@mail.pf' },
    { name: 'Buy http://spam.example now', phone: '87 12 34 56', email: 'teva@mail.pf' },
    { name: 'Teva Tetuanui', phone: '87 12', email: 'teva@mail.pf' },
    { name: 'Teva Tetuanui', phone: '87 12 34 56', email: 'teva@mail' },
  ]) {
    const { status, data } = await post(order({ customer }), env({ DRY_RUN: '1' }));
    assert.equal(status, 400, JSON.stringify(customer));
    assert.equal(data.error, 'customer');
  }
});

await test('hidden models, missing colours and bad quantities are refused', async () => {
  const hidden = await post(order({ items: [{ id: 'rhino', colour: 'gris', qty: 1 }] }), env({ DRY_RUN: '1' }));
  assert.equal(hidden.data.error, 'model');
  const noColour = await post(order({ items: [{ id: 'flexi-rex', qty: 1 }] }), env({ DRY_RUN: '1' }));
  assert.equal(noColour.data.error, 'colour');
  const qty = await post(order({ items: [{ id: 'flexi-rex', colour: 'vert', qty: 99 }] }), env({ DRY_RUN: '1' }));
  assert.equal(qty.data.error, 'qty');
  const empty = await post(order({ items: [] }), env({ DRY_RUN: '1' }));
  assert.equal(empty.data.error, 'empty');
});

await test('robots filling the hidden field are refused', async () => {
  const { status } = await post(order({ website: 'http://spam' }), env({ DRY_RUN: '1' }));
  assert.equal(status, 400);
});

await test('other websites are refused; the shop site gets CORS headers', async () => {
  const other = await post(order(), env({ DRY_RUN: '1' }), 'https://evil.example');
  assert.equal(other.status, 403);
  const pre = await worker.fetch(new Request('https://orders.example/', { method: 'OPTIONS', headers: { Origin: ORIGIN } }), env());
  assert.equal(pre.status, 204);
  assert.equal(pre.headers.get('Access-Control-Allow-Origin'), ORIGIN);
});

await test('health check says what is configured, never the key', async () => {
  const r = await worker.fetch(new Request('https://orders.example/'), env({ BREVO_API_KEY: 'secret', DRY_RUN: '1' }));
  const data = await r.json();
  assert.equal(data.brevoKey, true);
  assert.equal(data.dryRun, true);
  assert.equal(data.orderLogEmail, '');
  assert.ok(!JSON.stringify(data).includes('secret'));
});

await test('helpers', async () => {
  assert.equal(_test.frs(12500), '12 500 frs');
  assert.equal(_test.tahitiDate(new Date('2026-12-16T03:30:00Z')).iso, '2026-12-15');
  assert.deepEqual(_test.parseCsv('a;b\n"x;y";"say ""hi"""'), [['a', 'b'], ['x;y', 'say "hi"']]);
});

console.log(`\n${passed} tests passed`);
