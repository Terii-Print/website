/**
 * Terii Print — order e-mail service (Cloudflare Worker).
 *
 * The site (GitHub Pages) can't send e-mail itself. When a customer confirms
 * their basket, the site POSTs the order here. This service:
 *   1. checks the customer's details and the basket,
 *   2. reads names, colours and prices again from the published catalogue
 *      (CATALOGUE_URL), so a tampered basket can't change a price,
 *   3. sends the order to the shop (SHOP_EMAIL) and a confirmation to the
 *      customer, through Brevo's transactional e-mail API.
 *
 * Settings (wrangler.toml [vars], or the Cloudflare dashboard):
 *   SHOP_EMAIL       where orders go; customers' replies come here too
 *   ORDER_LOG_EMAIL  optional: also gets a copy of every order (an archive),
 *                    e.g. teriiprint@gmail.com; several separated by commas
 *   SENDER_EMAIL     sender verified in Brevo           commandes@teriiprint.store
 *   SENDER_NAME      sender name                        Terii Print
 *   CATALOGUE_URL    the site's catalogue folder        https://teriiprint.store/catalogue/
 *   ALLOWED_ORIGINS  sites allowed to post orders       https://teriiprint.store (commas between several)
 *   DRY_RUN          "1": send nothing, return the e-mails in the answer (for tests)
 * Secret (never in a file): BREVO_API_KEY
 * Optional binding: ORDER_LIMITER (Workers rate limiting), see README.
 *
 * Single file, no dependencies: it can be pasted into the Cloudflare
 * dashboard editor as is.
 */

const BREVO_URL = 'https://api.brevo.com/v3/smtp/email';
const MAX_LINES = 30;
const MAX_QTY = 20;
const MAX_BODY = 20000;

export default {
  async fetch(request, env) {
    const cors = corsHeaders(request, env);
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: cors ? 204 : 403, headers: cors || {} });
    }
    if (request.method === 'GET') {
      return json(200, {
        ok: true,
        service: 'Terii Print — commandes',
        dryRun: dryRun(env),
        brevoKey: Boolean(env.BREVO_API_KEY),
        shopEmail: env.SHOP_EMAIL || '',
        orderLogEmail: logRecipients(env).join(', '),
        catalogue: env.CATALOGUE_URL || '',
      }, cors);
    }
    if (request.method !== 'POST') return json(405, fail('method', 'Méthode non acceptée.'), cors);
    if (!cors) return json(403, fail('origin', 'Ce site n’est pas autorisé à envoyer des commandes.'), {});

    try {
      if (env.ORDER_LIMITER) {
        const ip = request.headers.get('CF-Connecting-IP') || 'unknown';
        const { success } = await env.ORDER_LIMITER.limit({ key: ip });
        if (!success) return json(429, fail('rate', 'Trop de commandes envoyées. Réessayez dans un moment.'), cors);
      }

      const raw = await request.text();
      if (raw.length > MAX_BODY) return json(413, fail('size', 'Commande trop longue.'), cors);
      let body;
      try {
        body = JSON.parse(raw);
      } catch {
        return json(400, fail('json', 'Commande illisible.'), cors);
      }

      const order = await buildOrder(body, env);
      if (order.error) return json(400, fail(order.error, order.message), cors);

      const shopMail = shopEmail(order, env);
      const customerMail = customerEmail(order, env);
      if (dryRun(env)) {
        return json(200, {
          ok: true, order: order.number, total: order.total, receipt: true, dryRun: true,
          emails: [shopMail, customerMail],
        }, cors);
      }
      if (!env.BREVO_API_KEY) {
        return json(503, fail('config', 'Le service d’e-mail n’est pas encore configuré.'), cors);
      }

      // The shop's copy goes first and matters most: without it the order is
      // lost, so the site falls back to sending it by message, and the
      // customer gets no acknowledgement for an order the shop never got.
      // Brevo accepting it (2xx) is the confirmation; then the receipt goes.
      const shopSent = await sendBrevo(shopMail, env);
      if (!shopSent.ok) {
        console.log(`order ${order.number}: shop e-mail failed (${shopSent.status})`);
        return json(502, fail('mail', 'La commande n’a pas pu être envoyée par e-mail.'), cors);
      }
      const receipt = await sendBrevo(customerMail, env);
      if (!receipt.ok) console.log(`order ${order.number}: customer e-mail failed (${receipt.status})`);
      console.log(`order ${order.number}: ${order.lines.length} line(s), ${order.total} frs`);
      return json(200, { ok: true, order: order.number, total: order.total, receipt: receipt.ok }, cors);
    } catch (e) {
      console.log(`error: ${e && e.message}`);
      return json(500, fail('server', 'Erreur du service de commande. Réessayez ou envoyez votre commande par message.'), cors);
    }
  },
};

// ---------------------------------------------------------------- HTTP

function dryRun(env) {
  return String(env.DRY_RUN || '') === '1';
}

/** CORS headers for an allowed origin; null when the origin isn't allowed. */
function corsHeaders(request, env) {
  const origin = request.headers.get('Origin') || '';
  const allowed = String(env.ALLOWED_ORIGINS || '').split(',').map((s) => s.trim().replace(/\/$/, '')).filter(Boolean);
  if (allowed.length && !allowed.includes(origin)) return null;
  return {
    'Access-Control-Allow-Origin': allowed.length ? origin : '*',
    'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

function json(status, data, headers) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...(headers || {}) },
  });
}

function fail(error, message) {
  return { ok: false, error, message };
}

// ---------------------------------------------------------------- order

/** Checks the request and builds the order from the catalogue. */
async function buildOrder(body, env) {
  if (!body || typeof body !== 'object') return { error: 'json', message: 'Commande illisible.' };
  if (body.website) return { error: 'spam', message: 'Commande refusée.' }; // honeypot field, empty for people

  const c = body.customer || {};
  const customer = {
    name: clean(c.name, 80),
    phone: clean(c.phone, 30),
    email: clean(c.email, 120),
  };
  const err = nameError(customer.name) || phoneError(customer.phone) || emailError(customer.email);
  if (err) return { error: 'customer', message: err };

  const items = Array.isArray(body.items) ? body.items : [];
  if (!items.length) return { error: 'empty', message: 'Le panier est vide.' };
  if (items.length > MAX_LINES) return { error: 'lines', message: 'Trop de lignes dans le panier.' };

  if (!env.CATALOGUE_URL) return { error: 'config', message: 'Le service de commande n’est pas encore configuré.' };
  const cat = await loadCatalogue(env.CATALOGUE_URL);

  const lines = [];
  for (const it of items) {
    const id = String((it && it.id) || '');
    const qty = Number(it && it.qty);
    const m = cat.models.get(id);
    if (!m || !isLive(m)) return { error: 'model', message: 'Un modèle du panier n’est plus disponible. Mettez votre panier à jour.' };
    if (!Number.isInteger(qty) || qty < 1 || qty > MAX_QTY) return { error: 'qty', message: 'Quantité invalide.' };
    const required = colourIds(m.colours_required, cat);
    const choice = colourIds(m.colours_choice, cat);
    let colourText;
    if (choice.length) {
      const col = it.colour ? cat.colourId(String(it.colour)) : null;
      if (!col || !choice.includes(col)) return { error: 'colour', message: `Choisissez une couleur pour « ${m.name} ».` };
      colourText = cat.colourName(col);
    } else {
      colourText = required.map((r) => cat.colourName(r)).join(' + ');
    }
    const price = parseInt(String(m.price).replace(/[^0-9]/g, ''), 10) || 0;
    lines.push({
      id, name: m.name, colour: colourText, qty, price, lineTotal: price * qty,
      toy: yes(m.toy),
    });
  }

  const now = new Date();
  return {
    number: orderNumber(now),
    date: tahitiDate(now),
    customer,
    lines,
    total: lines.reduce((s, l) => s + l.lineTotal, 0),
    toy: lines.some((l) => l.toy),
    settings: cat.settings,
  };
}

/** Same main rules as the site: switched on, allowed licence, makes, price. */
function isLive(m) {
  if (!yes(m.visible) || String(m.to_check || '').trim()) return false;
  const lic = normalize(m.licence);
  if (/(^|[^a-z])nc([^a-z]|$)/.test(lic) || /personal|personnel|other|autre/.test(lic) || !lic) return false;
  if (!(parseInt(String(m.makes).replace(/[^0-9]/g, ''), 10) > 0)) return false;
  const end = String(m.licence_end || '').trim();
  if (end && /^\d{4}-\d{2}-\d{2}$/.test(end) && end < tahitiDate(new Date()).iso) return false;
  return parseInt(String(m.price).replace(/[^0-9]/g, ''), 10) > 0;
}

function colourIds(text, cat) {
  return String(text || '')
    .split(/[;|]/)
    .map((p) => p.replace(/\(.*\)\s*$/, '').trim())
    .filter(Boolean)
    .map((p) => cat.colourId(p))
    .filter(Boolean);
}

// ---------------------------------------------------------------- customer checks (same as the site)

function clean(v, max) {
  return String(v == null ? '' : v).replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);
}

function nameError(v) {
  if (!/^[\p{L}][\p{L}\p{M}'’.-]*(\s+[\p{L}][\p{L}\p{M}'’.-]*)+$/u.test(v) || v.length < 3) {
    return 'Indiquez votre prénom et votre nom (lettres uniquement).';
  }
  return null;
}

function phoneError(v) {
  if (!v) return 'Indiquez votre numéro de téléphone.';
  if (!/^[+0-9][0-9 .()-]*$/.test(v)) return 'Numéro de téléphone invalide.';
  const digits = v.replace(/[^0-9]/g, '');
  const intl = v.startsWith('+') || v.startsWith('00');
  const ok = intl ? digits.length >= 8 && digits.length <= 15 : digits.length === 8;
  return ok ? null : 'Numéro de téléphone incomplet.';
}

function emailError(v) {
  if (!v) return 'Indiquez votre adresse e-mail.';
  return /^[^\s@]+@[^\s@]+\.[A-Za-z]{2,}$/.test(v) ? null : 'Adresse e-mail invalide.';
}

// ---------------------------------------------------------------- catalogue

async function loadCatalogue(base) {
  const root = base.endsWith('/') ? base : base + '/';
  const get = async (file, optional) => {
    const r = await fetch(root + file, { cf: { cacheTtl: 120 } });
    if (!r.ok) {
      if (optional) return '';
      throw new Error(`${file}: HTTP ${r.status}`);
    }
    return r.text();
  };
  const [modelsCsv, coloursCsv, settingsCsv] = await Promise.all([
    get('models.csv'), get('colours.csv'), get('settings.csv', true),
  ]);
  const models = new Map(records(modelsCsv).map((m) => [m.id, m]));
  const colours = records(coloursCsv);
  const byKey = new Map();
  for (const c of colours) {
    byKey.set(normalize(c.id), c.id);
    byKey.set(normalize(c.name), c.id);
  }
  const names = new Map(colours.map((c) => [c.id, c.name || c.id]));
  const settings = {};
  for (const r of records(settingsCsv)) settings[String(r.key || '').toLowerCase()] = r.value || '';
  return {
    models,
    settings,
    colourId: (v) => byKey.get(normalize(v)) || null,
    colourName: (id) => names.get(id) || id,
  };
}

/** RFC 4180 CSV (quotes, line breaks in quotes), comma or semicolon. */
function parseCsv(text) {
  text = String(text || '').replace(/^\uFEFF/, '');
  const head = text.split(/\r?\n/, 1)[0] || '';
  const count = (ch) => (head.replace(/"[^"]*"/g, '').split(ch).length - 1);
  const delim = count(';') > count(',') ? ';' : ',';
  const rows = [];
  let row = [], field = '', q = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) {
      if (ch === '"') {
        if (text[i + 1] === '"') { field += '"'; i++; } else q = false;
      } else field += ch;
    } else if (ch === '"') q = true;
    else if (ch === delim) { row.push(field); field = ''; }
    else if (ch === '\n' || ch === '\r') {
      row.push(field); field = ''; rows.push(row); row = [];
      if (ch === '\r' && text[i + 1] === '\n') i++;
    } else field += ch;
  }
  if (field || row.length) { row.push(field); rows.push(row); }
  return rows.filter((r) => r.some((f) => f.trim()));
}

function records(text) {
  const rows = parseCsv(text);
  if (!rows.length) return [];
  const keys = rows[0].map((h) => h.trim().toLowerCase().replace(/\s+/g, '_'));
  return rows.slice(1).map((r) => Object.fromEntries(keys.map((k, i) => [k, String(r[i] == null ? '' : r[i]).trim()])));
}

function yes(v) {
  return ['yes', 'y', 'oui', 'o', 'true', 'vrai', '1', 'x'].includes(normalize(v));
}

function normalize(v) {
  return String(v || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
}

// ---------------------------------------------------------------- dates, numbers

/** Tahiti is UTC−10 all year (no summer time). */
function tahitiDate(d) {
  const t = new Date(d.getTime() - 10 * 3600 * 1000);
  const p = (n) => String(n).padStart(2, '0');
  const y = t.getUTCFullYear(), mo = p(t.getUTCMonth() + 1), da = p(t.getUTCDate());
  return {
    iso: `${y}-${mo}-${da}`,
    short: `${String(y).slice(2)}${mo}${da}`,
    text: `${da}/${mo}/${y} à ${p(t.getUTCHours())} h ${p(t.getUTCMinutes())}`,
  };
}

/** TP-261215-K7QM: date in Tahiti + 4 random characters. */
function orderNumber(d) {
  const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  const bytes = new Uint8Array(4);
  crypto.getRandomValues(bytes);
  return `TP-${tahitiDate(d).short}-${[...bytes].map((b) => alphabet[b % alphabet.length]).join('')}`;
}

function frs(n, html) {
  const s = String(n).replace(/\B(?=(\d{3})+(?!\d))/g, html ? '&nbsp;' : ' ');
  return `${s}${html ? '&nbsp;' : ' '}frs`;
}

function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

// ---------------------------------------------------------------- e-mails

function linesTable(o) {
  const rows = o.lines.map((l) => `
      <tr>
        <td style="padding:8px 0;border-top:1px solid #d5e5e7">${l.qty}&nbsp;×</td>
        <td style="padding:8px 10px;border-top:1px solid #d5e5e7"><strong>${esc(l.name)}</strong>${l.colour ? `<br><span style="color:#4b636a">${esc(l.colour)}</span>` : ''}</td>
        <td style="padding:8px 0;border-top:1px solid #d5e5e7;text-align:right;white-space:nowrap">${frs(l.lineTotal, true)}</td>
      </tr>`).join('');
  return `<table role="presentation" style="width:100%;border-collapse:collapse;font-size:15px">${rows}
      <tr>
        <td colspan="2" style="padding:10px 0;border-top:2px solid #10252c"><strong>Total</strong></td>
        <td style="padding:10px 0;border-top:2px solid #10252c;text-align:right;white-space:nowrap;color:#cf4429;font-size:18px"><strong>${frs(o.total, true)}</strong></td>
      </tr></table>`;
}

function linesText(o) {
  return o.lines.map((l) => `- ${l.qty} × ${l.name}${l.colour ? ` (${l.colour})` : ''} : ${frs(l.lineTotal)}`).join('\n')
    + `\nTotal : ${frs(o.total)}`;
}

function page(title, inner) {
  return `<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><title>${esc(title)}</title></head>
<body style="margin:0;background:#f3f9f9;font-family:Arial,Helvetica,sans-serif;color:#10252c">
  <div style="max-width:560px;margin:0 auto;padding:20px">
    <div style="background:#085661;color:#fff;padding:14px 18px;border-radius:14px 14px 0 0;font-size:20px;font-weight:bold">Terii Print</div>
    <div style="background:#fff;padding:18px;border:1px solid #d5e5e7;border-top:0;border-radius:0 0 14px 14px;line-height:1.5">${inner}</div>
  </div>
</body></html>`;
}

/**
 * The confirmation the shop sends once it accepts the order: a text to copy
 * into the reply, with the date (and the pickup or delivery) to fill in.
 */
function confirmationText(o) {
  const first = o.customer.name.split(' ')[0];
  const place = String((o.settings || {}).shop_place || '').trim();
  return [
    `Ia ora na ${first},`,
    '',
    `Votre commande n° ${o.number} est confirmée. Total : ${frs(o.total)}.`,
    `Elle sera prête le [date]. ${place ? `Vous pourrez la retirer chez ${place}` : 'Vous pourrez la retirer'} [ou : nous vous la livrons le …].`,
    '',
    'Māuruuru !',
    'Terii Print',
  ].join('\n');
}

/** The order, for the shop. Replying writes straight to the customer. */
function shopEmail(o, env) {
  const c = o.customer;
  const subject = `Commande ${o.number} – ${c.name} – ${frs(o.total)}`;
  const tel = c.phone.replace(/[^0-9+]/g, '');
  const confirm = confirmationText(o);
  const html = page(subject, `
      <p style="margin:0 0 4px;font-size:18px"><strong>Nouvelle commande ${esc(o.number)}</strong></p>
      <p style="margin:0 0 14px;color:#4b636a">Le ${esc(o.date.text)} (heure de Tahiti)</p>
      <p style="margin:0 0 14px">
        <strong>${esc(c.name)}</strong><br>
        Téléphone : <a href="tel:${esc(tel)}">${esc(c.phone)}</a><br>
        E-mail : <a href="mailto:${esc(c.email)}">${esc(c.email)}</a>
      </p>
      ${linesTable(o)}
      <p style="margin:14px 0 10px;color:#4b636a;font-size:14px">Le client reçoit un accusé de réception automatique : sa commande n’est pas encore confirmée.
      Pas de paiement en ligne.</p>
      <p style="margin:0 0 6px"><strong>Pour accepter la commande</strong>, répondez à cet e-mail (la réponse part au client) avec, par exemple :</p>
      <div style="background:#f3f9f9;border:1px solid #d5e5e7;border-radius:10px;padding:10px 12px;font-size:14px;white-space:pre-line">${esc(confirm)}</div>`);
  const text = `Nouvelle commande ${o.number}\nLe ${o.date.text} (heure de Tahiti)\n\n${c.name}\nTéléphone : ${c.phone}\nE-mail : ${c.email}\n\n${linesText(o)}\n\n`
    + `Pour accepter la commande, répondez à cet e-mail avec, par exemple :\n\n${confirm}\n`;
  return {
    to: env.SHOP_EMAIL,
    toName: 'Terii Print',
    copyTo: logRecipients(env),
    replyTo: c.email,
    replyToName: c.name,
    subject,
    html,
    text,
  };
}

/**
 * The acknowledgement of receipt for the customer, sent once the shop's copy
 * has gone. Not a confirmation (the shop confirms by replying, once it has
 * accepted the order) and not an invoice (nothing is paid online).
 */
function customerEmail(o, env) {
  const c = o.customer;
  const first = c.name.split(' ')[0];
  const s = o.settings || {};
  const subject = `Commande n° ${o.number} bien reçue – Terii Print`;
  const place = String(s.shop_place || '').trim();
  const tahiti = String(s.tahiti_number || '').trim();
  const html = page(subject, `
      <p style="margin:0 0 12px">Ia ora na ${esc(first)},</p>
      <p style="margin:0 0 12px">Merci ! Nous avons bien reçu votre commande. Voici le récapitulatif.</p>
      <p style="margin:0 0 10px"><strong>Commande n° ${esc(o.number)}</strong><br><span style="color:#4b636a">Le ${esc(o.date.text)} (heure de Tahiti)</span></p>
      ${linesTable(o)}
      <p style="margin:14px 0 12px"><strong>Votre commande n’est pas encore confirmée.</strong> Chaque objet est imprimé pour vous :
      nous vérifions votre commande, puis nous vous la confirmons par e-mail ou au ${esc(c.phone)}, avec le délai,
      et on convient du retrait ou de la livraison. Aucun paiement n’a été effectué en ligne.</p>
      ${o.toy ? '<p style="margin:0 0 12px;background:#fff4d6;color:#8a5000;padding:10px 12px;border-radius:10px"><strong>Certains objets ne conviennent pas aux enfants de moins de 3&nbsp;ans.</strong></p>' : ''}
      ${place ? `<p style="margin:0 0 12px">Retrouvez nos objets chez ${esc(place)}.</p>` : ''}
      <p style="margin:0 0 12px">Une question ? Répondez simplement à cet e-mail.</p>
      <p style="margin:0">Māuruuru !<br><strong>Terii Print</strong> – Impression 3D à Tahiti</p>
      <p style="margin:16px 0 0;color:#4b636a;font-size:12px">Cet e-mail est un accusé de réception : ce n’est ni une confirmation de commande, ni une facture.${tahiti ? ` N° TAHITI : ${esc(tahiti)}.` : ''}</p>`);
  const text = `Ia ora na ${first},\n\nMerci ! Nous avons bien reçu votre commande. Voici le récapitulatif.\n\nCommande n° ${o.number}\nLe ${o.date.text} (heure de Tahiti)\n\n${linesText(o)}\n\n`
    + 'Votre commande n’est pas encore confirmée : nous la vérifions, puis nous vous la confirmons avec le délai, et on convient du retrait ou de la livraison. Aucun paiement n’a été effectué en ligne.\n'
    + (o.toy ? 'Certains objets ne conviennent pas aux enfants de moins de 3 ans.\n' : '')
    + (place ? `Retrouvez nos objets chez ${place}.\n` : '')
    + '\nMāuruuru !\nTerii Print – Impression 3D à Tahiti\n';
  return {
    to: c.email,
    toName: c.name,
    replyTo: env.SHOP_EMAIL,
    replyToName: 'Terii Print',
    subject,
    html,
    text,
  };
}

/**
 * The ORDER_LOG_EMAIL addresses that look valid and differ from SHOP_EMAIL.
 * One that doesn't look valid is left out, so it can't get the shop's
 * e-mail refused (and the order lost).
 */
function logRecipients(env) {
  const shop = String(env.SHOP_EMAIL || '').trim().toLowerCase();
  const seen = new Set([shop]);
  const out = [];
  for (const raw of String(env.ORDER_LOG_EMAIL || '').split(',')) {
    const a = raw.trim();
    if (!a || seen.has(a.toLowerCase())) continue;
    if (emailError(a)) {
      console.log(`ORDER_LOG_EMAIL: « ${a} » ignored (not an e-mail address)`);
      continue;
    }
    seen.add(a.toLowerCase());
    out.push(a);
  }
  return out;
}

/** One e-mail through Brevo (HTML body; Brevo takes one body type). */
async function sendBrevo(mail, env) {
  const r = await fetch(BREVO_URL, {
    method: 'POST',
    headers: { 'api-key': env.BREVO_API_KEY, 'content-type': 'application/json', accept: 'application/json' },
    body: JSON.stringify({
      sender: { name: env.SENDER_NAME || 'Terii Print', email: env.SENDER_EMAIL || env.SHOP_EMAIL },
      to: [mail.to, ...(mail.copyTo || [])].map((email) => ({ email, name: mail.toName })),
      replyTo: { email: mail.replyTo, name: mail.replyToName },
      subject: mail.subject,
      htmlContent: mail.html,
      tags: ['commande'],
    }),
  });
  return { ok: r.ok, status: r.status };
}

// For the tests (server/order-mailer/test.mjs).
export const _test = { parseCsv, records, nameError, phoneError, emailError, orderNumber, tahitiDate, frs, isLive, logRecipients, confirmationText };
