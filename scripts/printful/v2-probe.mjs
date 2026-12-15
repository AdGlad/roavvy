#!/usr/bin/env node
// M215: proves what Printful's v2 Orders API keeps, against v1, on the DEV
// store only. Every order it makes is a DRAFT (never confirmed) and is
// deleted at the end (pass --keep to leave them for a look in the dashboard).
//
//   cd apps/functions && npm run build      # the probe uses the built payload code
//   node scripts/printful/v2-probe.mjs [--keep] [--only=<case>]
//
// For each case (tee / tank / rib; front+back, front+mark label, multi-item)
// it builds the order with the functions' own code (lib/orderPipeline.js:
// buildPrintfulOrderBody for v1, buildPrintfulOrderBodyV2 for v2, and
// lib/printfulV2.js submitPrintfulOrderV2 with confirm=false), creates a v1
// draft and a v2 draft from the same print files, waits for Printful to
// process them, reads both back through /v2/orders/{id}/order-items and
// checks that the v2 order kept every placement, file URL and position the
// v1 order has, at the same cost. It also checks that v1's lookups find a
// v2-created order (same id, same item ids) and that a repeated external_id
// is refused as OR-13.
//
// Print files: real dev print files (front/back/label from the dev bucket),
// staged once at gs://roavvy-dev.firebasestorage.app/probe/m215/ at each
// garment's print-area size (sips) with a Firebase download token, so
// Printful can fetch them. Needs gcloud (dev access) and macOS sips.
//
// The Printful key is read from Secret Manager (roavvy-dev) and never printed.

import { execFileSync } from 'node:child_process';
import { mkdtempSync, existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { randomUUID } from 'node:crypto';

const PROJECT = 'roavvy-dev'; // never prod
const BUCKET = 'roavvy-dev.firebasestorage.app';
const STAGE = `gs://${BUCKET}/probe/m215`;
const API = 'https://api.printful.com';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const lib = join(root, 'apps/functions/lib');
if (!existsSync(join(lib, 'printfulV2.js'))) {
  console.error('Build the functions first: (cd apps/functions && npm run build)');
  process.exit(2);
}
const require = createRequire(import.meta.url);
const { buildPrintfulOrderBody, buildPrintfulOrderBodyV2 } = require(join(lib, 'orderPipeline.js'));
const { printfulOrderFiles } = require(join(lib, 'printfulOrder.js'));
const { submitPrintfulOrderV2 } = require(join(lib, 'printfulV2.js'));

const args = process.argv.slice(2);
const KEEP = args.includes('--keep');
const ONLY = (args.find((a) => a.startsWith('--only=')) ?? '').slice(7);

const gcloud = (a, opts = {}) =>
  execFileSync('gcloud', a, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], ...opts }).trim();
const key = gcloud(['secrets', 'versions', 'access', 'latest', '--secret', 'PRINTFUL_API_KEY', '--project', PROJECT]);
const headers = { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' };

async function call(method, path, body) {
  const r = await fetch(API + path, { method, headers, body: body ? JSON.stringify(body) : undefined });
  let json = null;
  try {
    json = await r.json();
  } catch {
    // 204
  }
  return { status: r.status, ok: r.ok, json };
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// ── Print files ──────────────────────────────────────────────────────────────

// name → [source folder, width, height] (print areas from garment_placements.json @150 dpi)
const FILES = {
  front: ['front_print_files', 1800, 2400], // tee / tank front 12×16
  back: ['back_print_files', 1800, 2400], // tee back 12×16
  label: ['label_files', 450, 450], // tee / rib mark label 3×3
  tank_back: ['back_print_files', 1500, 1800], // tank back 10×12
  tank_label: ['label_files', 300, 113], // tank inside label 2×0.75
  rib_front: ['front_print_files', 1050, 1200], // rib 7×8
  rib_back: ['back_print_files', 1050, 1200],
};

function stagedToken() {
  try {
    const d = JSON.parse(gcloud(['storage', 'objects', 'describe', `${STAGE}/label.png`, '--format=json']));
    const all = Object.keys(FILES).every((n) => {
      try {
        gcloud(['storage', 'objects', 'describe', `${STAGE}/${n}.png`, '--format=value(name)']);
        return true;
      } catch {
        return false;
      }
    });
    return all ? d.metadata?.firebaseStorageDownloadTokens ?? d.custom_fields?.firebaseStorageDownloadTokens ?? null : null;
  } catch {
    return null;
  }
}

function latest(folder) {
  const lines = gcloud(['storage', 'ls', '-l', `gs://${BUCKET}/${folder}/**`])
    .split('\n')
    .filter((l) => l.includes('gs://'))
    .map((l) => l.trim().split(/\s+/))
    .sort((a, b) => a[1].localeCompare(b[1]));
  return lines[lines.length - 1][2];
}

function stage() {
  const existing = stagedToken();
  if (existing) return existing;
  console.log('Staging dev print files at', STAGE);
  const dir = mkdtempSync(join(tmpdir(), 'm215-'));
  const token = randomUUID();
  const sources = {};
  for (const [name, [folder, w, h]] of Object.entries(FILES)) {
    sources[folder] ??= (() => {
      const local = join(dir, `${folder}.png`);
      gcloud(['storage', 'cp', latest(folder), local]);
      return local;
    })();
    const out = join(dir, `${name}.png`);
    execFileSync('sips', ['-z', String(h), String(w), sources[folder], '--out', out], { stdio: 'ignore' });
    gcloud(['storage', 'cp', out, `${STAGE}/${name}.png`]);
    gcloud(['storage', 'objects', 'update', `${STAGE}/${name}.png`, `--custom-metadata=firebaseStorageDownloadTokens=${token}`]);
  }
  return token;
}

const token = stage();
const url = (name) =>
  `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/${encodeURIComponent(`probe/m215/${name}.png`)}?alt=media&token=${token}`;

// ── Cases ────────────────────────────────────────────────────────────────────

const TEE = 505; // Gildan 64000 Black / M (product 12)
const TANK = 22546; // product 857 Black / M
const RIB = 20145; // product 780 Black / M

// [variant, front, back, label, labelType, quantity]
const d = (variant, front, back, label, labelType, quantity = 1) => ({
  printfulVariantId: variant,
  quantity,
  files: printfulOrderFiles(front && url(front), back && url(back), label && url(label), labelType),
});

const CASES = {
  tee_front_back: { designs: [d(TEE, 'front', 'back', 'label', 'label_outside')] },
  tee_front_label_outside: { designs: [d(TEE, 'front', null, 'label', 'label_outside')] },
  tee_front_label_inside: { designs: [d(TEE, 'front', null, 'label', 'label_inside')], note: 'M302 candidate' },
  tee_front_only: { designs: [d(TEE, 'front', null, null, 'label_outside')], note: 'mark-free' },
  tank_front_back: { designs: [d(TANK, 'front', 'tank_back', 'tank_label', 'label_inside')] },
  tank_front_label_inside: { designs: [d(TANK, 'front', null, 'tank_label', 'label_inside')] },
  rib_front_back: { designs: [d(RIB, 'rib_front', 'rib_back', 'label', 'label_outside')] },
  rib_front_label_outside: { designs: [d(RIB, 'rib_front', null, 'label', 'label_outside')] },
  multi_tee_tank: {
    designs: [d(TEE, 'front', 'back', 'label', 'label_outside', 2), d(TANK, 'front', null, 'tank_label', 'label_inside')],
  },
};

const RECIPIENT = {
  name: 'Roavvy Probe',
  address1: '1 Macquarie St',
  address2: '',
  city: 'Sydney',
  state_code: 'NSW',
  zip: '2000',
  country_code: 'AU',
  phone: '',
};

function bodies(index, designs, ts) {
  // Printful external ids are at most 32 characters.
  const common = { orderNumber: undefined, recipient: RECIPIENT, designs, logoUrl: '', gift: null };
  return {
    v1: buildPrintfulOrderBody({ ...common, shopifyOrderId: `m215-${ts}-${index}-v1` }),
    v2: buildPrintfulOrderBodyV2({ ...common, shopifyOrderId: `m215-${ts}-${index}-v2` }),
  };
}

/** Waits until the order's costs are calculated and every item has its placements. */
async function settled(id, wantPlacements) {
  for (let i = 0; i < 30; i++) {
    const o = await call('GET', `/v2/orders/${id}`);
    const items = await call('GET', `/v2/orders/${id}/order-items`);
    const placed = (items.json?.data ?? []).reduce((n, it) => n + (it.placements?.length ?? 0), 0);
    if (o.json?.data?.costs?.calculation_status === 'done' && placed >= wantPlacements) {
      return { order: o.json.data, items: items.json.data, waitedS: i * 2 };
    }
    await sleep(2000);
  }
  const o = await call('GET', `/v2/orders/${id}`);
  const items = await call('GET', `/v2/orders/${id}/order-items`);
  return { order: o.json?.data, items: items.json?.data ?? [], waitedS: 60, timedOut: true };
}

const shape = (items) =>
  items.map((it) => ({
    variant: it.catalog_variant_id,
    quantity: it.quantity,
    placements: (it.placements ?? [])
      .map((p) => ({
        placement: p.placement,
        technique: p.technique,
        urls: p.layers.map((l) => l.url),
        positions: p.layers.map((l) => l.position),
      }))
      .sort((a, b) => a.placement.localeCompare(b.placement)),
  }));

const created = [];
const results = [];
const ts = Date.now();

try {
  for (const [index, [name, c]] of Object.entries(CASES).entries()) {
    if (ONLY && name !== ONLY) continue;
    const { v1, v2 } = bodies(index, c.designs, ts);
    const want = c.designs.reduce((n, x) => n + x.files.length, 0);
    const row = { case: name, note: c.note ?? '', sent: c.designs.map((x) => x.files.map((f) => f.type).join('+')).join(' | ') };

    // v2 — through the functions' own submit code, as a draft.
    const s2 = await submitPrintfulOrderV2(fetch, key, v2, false);
    const v2Id = s2.data.result?.id;
    row.v2 = v2Id ? 'created' : `refused: ${s2.data.error?.message}`;
    if (v2Id) created.push(['v2', v2Id]);

    // v1 — exactly the URL the functions use outside prod.
    const r1 = await call('POST', '/orders?confirm=false', v1);
    const v1Id = r1.json?.result?.id;
    row.v1 = v1Id ? 'created' : `refused: ${r1.json?.error?.message ?? r1.json?.result ?? r1.status}`;
    if (v1Id) created.push(['v1', v1Id]);

    const a2 = v2Id ? await settled(v2Id, want) : null;
    const a1 = v1Id ? await settled(v1Id, want) : null;
    if (a2) {
      const got = shape(a2.items);
      const sentPairs = c.designs.map((x) => x.files.map((f) => [f.type, f.url]).sort().map((p) => p.join(' ')).join(','));
      const gotPairs = got.map((it) => it.placements.flatMap((p) => p.urls.map((u) => [p.placement, u])).sort().map((p) => p.join(' ')).join(','));
      row.v2KeptPlacements = JSON.stringify(sentPairs) === JSON.stringify(gotPairs);
      row.v2Placements = got.map((it) => it.placements.map((p) => p.placement).join('+')).join(' | ');
      row.v2Subtotal = a2.order?.costs?.subtotal;
      row.v2Shipping = a2.order?.costs?.shipping;
      row.v2Total = a2.order?.costs?.total;
      row.currency = a2.order?.costs?.currency;
      row.v2WaitS = a2.waitedS;
      row.v2Positions = got.map((it) => Object.fromEntries(it.placements.map((p) => [p.placement, p.positions[0]])));
      // v1 lookups on a v2-created order (findPrintfulOrderId, fulfilment, M250).
      const byExt = await call('GET', `/orders/@${encodeURIComponent(v2.external_id)}`);
      const byId = await call('GET', `/orders/${v2Id}`);
      row.v1LookupOfV2 =
        byExt.json?.result?.id === v2Id && byId.json?.result?.id === v2Id &&
        JSON.stringify((byId.json?.result?.items ?? []).map((i) => i.id)) === JSON.stringify(a2.items.map((i) => i.id));
      // v1's view of the v2 order's files (what the fulfilment code would read).
      row.v1ViewOfV2Files = (byId.json?.result?.items ?? []).map((i) => i.files.filter((f) => f.type !== 'preview').map((f) => `${f.type}:${f.status}`).join('+')).join(' | ');
    }
    if (a1) {
      const got1 = shape(a1.items);
      row.v1Placements = got1.map((it) => it.placements.map((p) => p.placement).join('+')).join(' | ');
      row.v1Subtotal = a1.order?.costs?.subtotal;
      row.v1Positions = got1.map((it) => Object.fromEntries(it.placements.map((p) => [p.placement, p.positions[0]])));
      if (a2) {
        // Same variants, quantities, placements and techniques. (URLs: the
        // same file on both, checked above for v2; positions are reported
        // separately — v1 stores none, v2 stores the fitted area.)
        const strip = (items) =>
          JSON.stringify(items.map((i) => ({ ...i, placements: i.placements.map((p) => ({ placement: p.placement, technique: p.technique })) })));
        row.sameAsV1 = strip(shape(a2.items)) === strip(got1);
        row.sameCost = a2.order?.costs?.subtotal === a1.order?.costs?.subtotal;
      }
    }
    // Idempotency: the same external_id again → OR-13 (normalised).
    if (v2Id && name === 'tee_front_back') {
      const dup = await submitPrintfulOrderV2(fetch, key, v2, false);
      row.duplicate = dup.data.error?.api_error_code === 'OR-13' ? 'OR-13' : `unexpected: ${JSON.stringify(dup.data)}`;
    }
    results.push(row);
    console.log(JSON.stringify(row));
  }
} finally {
  if (!KEEP) {
    for (const [api, id] of created) {
      const r = api === 'v2' ? await call('DELETE', `/v2/orders/${id}`) : await call('DELETE', `/orders/${id}`);
      if (!r.ok) console.error(`could not delete ${api} draft ${id}: HTTP ${r.status}`);
    }
    console.log(`deleted ${created.length} draft orders`);
  } else {
    console.log('kept drafts:', created.map(([a, id]) => `${a}:${id}`).join(' '));
  }
}

// ── Matrix ───────────────────────────────────────────────────────────────────
console.log('\n| case | sent | v1 | v2 | v2 kept every placement + file | same placements/positions as v1 | v1 subtotal | v2 subtotal | v1 lookups find the v2 order |');
console.log('|---|---|---|---|---|---|---|---|---|');
for (const r of results) {
  console.log(
    `| ${r.case}${r.note ? ` (${r.note})` : ''} | ${r.sent} | ${r.v1} | ${r.v2} | ${r.v2KeptPlacements ?? '-'} | ${r.sameAsV1 ?? '-'} | ${r.v1Subtotal ?? '-'} | ${r.v2Subtotal ?? '-'} ${r.currency ?? ''} | ${r.v1LookupOfV2 ?? '-'} |`,
  );
}
const bad = results.filter((r) => r.v2 !== 'created' || r.v2KeptPlacements !== true || r.v1LookupOfV2 !== true || (r.v1 === 'created' && (r.sameAsV1 !== true || r.sameCost !== true)));
console.log(bad.length ? `\nNO-GO: ${bad.map((r) => r.case).join(', ')}` : '\nGO: v2 kept every placement and file, at the v1 cost where v1 accepts the order.');
process.exit(bad.length ? 1 : 0);
