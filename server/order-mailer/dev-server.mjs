// Runs the order service on your computer, without Cloudflare, in test mode:
//   node server/order-mailer/dev-server.mjs
// Then put http://localhost:8787/ as order_endpoint in web/catalogue/settings.csv
// and run the site with `flutter run -d chrome --web-port 8080`.
// Every order is printed here instead of being e-mailed (DRY_RUN=1).
// Settings use the same names as wrangler.toml, as environment variables.
import http from 'node:http';
import worker from './worker.js';

const port = Number(process.env.PORT || 8787);
const env = {
  SHOP_EMAIL: 'teriiprint@outlook.com',
  SENDER_NAME: 'Terii Print',
  CATALOGUE_URL: 'http://localhost:8080/catalogue/',
  ALLOWED_ORIGINS: 'http://localhost:8080',
  DRY_RUN: '1',
  ...Object.fromEntries(
    ['SHOP_EMAIL', 'ORDER_LOG_EMAIL', 'SENDER_EMAIL', 'SENDER_NAME', 'CATALOGUE_URL', 'ALLOWED_ORIGINS', 'DRY_RUN', 'BREVO_API_KEY']
      .filter((k) => process.env[k] !== undefined)
      .map((k) => [k, process.env[k]]),
  ),
};

http.createServer(async (req, res) => {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const headers = new Headers();
  for (const [k, v] of Object.entries(req.headers)) if (typeof v === 'string') headers.set(k, v);
  const request = new Request(`http://localhost:${port}${req.url}`, {
    method: req.method,
    headers,
    body: ['GET', 'HEAD', 'OPTIONS'].includes(req.method) ? undefined : Buffer.concat(chunks),
  });
  const r = await worker.fetch(request, env);
  const out = Buffer.from(await r.arrayBuffer());
  res.writeHead(r.status, Object.fromEntries(r.headers));
  res.end(out);
  if (req.method === 'POST') {
    const data = JSON.parse(out.toString());
    console.log(`\n${r.status} ${data.ok ? data.order + ', ' + data.total + ' frs' : data.message}`);
    for (const m of data.emails || []) console.log(`\n--- To: ${m.to} | Reply-To: ${m.replyTo}\n--- ${m.subject}\n${m.text}`);
  }
}).listen(port, () => {
  console.log(`Order service (test mode: ${env.DRY_RUN === '1'}) on http://localhost:${port}/`);
  console.log(`Catalogue: ${env.CATALOGUE_URL}  Allowed site: ${env.ALLOWED_ORIGINS}`);
});
