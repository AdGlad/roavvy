#!/usr/bin/env node
// M295 (ADR-192): checks pricing.json against Printful's live costs.
//
//   node scripts/pricing/check-margins.mjs            # summary table
//   node scripts/pricing/check-margins.mjs --verbose  # every colour and size
//
// For every garment x stocked colour x offered size x sides it computes
// Printful's AUD cost (v2 catalog prices, before GST): the base (one print
// area included), plus the second side for front & back, plus the label the
// Roavvy mark needs on a one-side design (the garment's markLabel in
// apps/functions/src/assets/garment_placements.json). It then compares the
// schedule price with the rule's minimum (pricing.json `rule`).
//
// Exits 1 when a schedule price is below its minimum (a documented exception
// such as "tee.one" uses its own floor), or when a stocked colour costs more
// than the usual tier of its size band (a cheaper colour is only noted).
// Read-only: GET requests only.
//
// Secrets: the Printful key comes from PRINTFUL_API_KEY, or Secret Manager
// (roavvy-prod) via gcloud. It is never printed.

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { REPO, bandOf, checkRow, costOf, loadPricing, tierOutliers } from './pricingRules.mjs';

const PROD_STORE_ID = '17893325';
const verbose = process.argv.includes('--verbose');

function printfulKey() {
  if (process.env.PRINTFUL_API_KEY) return process.env.PRINTFUL_API_KEY.trim();
  return execFileSync(
    'gcloud',
    ['secrets', 'versions', 'access', 'latest', '--secret', 'PRINTFUL_API_KEY', '--project', 'roavvy-prod'],
    { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
  ).trim();
}

/** Stocked (colour, size) → Printful variant id per garment, from the functions' tables. */
export function stockedVariants() {
  const src = (p) => readFileSync(join(REPO, 'apps/functions/src', p), 'utf8');
  const tee = [];
  for (const m of src('printDimensions.ts').matchAll(/'gid:\/\/shopify\/ProductVariant\/\d+':\s*(\d+),\s*\/\/\s*([^/\n]+?)\s*\/\s*(\S+)/g)) {
    tee.push({ colour: m[2].trim(), size: m[3].trim(), variant: Number(m[1]) });
  }
  const keyed = (prefix) => {
    const out = [];
    const re = new RegExp(`'roavvy:${prefix}:([^:']+):([^']+)':\\s*(\\d+),`, 'g');
    for (const m of src('garments.ts').matchAll(re)) {
      // Only the Printful tables have small ids (Shopify GIDs are strings).
      out.push({ colour: m[1], size: m[2], variant: Number(m[3]) });
    }
    return out;
  };
  return { tee, tank: keyed('tank'), rib: keyed('rib') };
}

async function printfulPrices(key, productId) {
  const variants = new Map();
  let placements = null;
  for (let offset = 0; ; offset += 100) {
    const res = await fetch(
      `https://api.printful.com/v2/catalog-products/${productId}/prices?currency=AUD&limit=100&offset=${offset}`,
      { headers: { Authorization: `Bearer ${key}`, 'X-PF-Store-Id': PROD_STORE_ID } },
    );
    if (!res.ok) throw new Error(`Printful prices ${productId}: HTTP ${res.status}`);
    const j = await res.json();
    if (j.data.currency !== 'AUD') throw new Error(`Printful answered in ${j.data.currency}, not AUD`);
    placements ??= Object.fromEntries(
      j.data.product.placements.filter((p) => p.technique_key === 'dtg').map((p) => [p.id, Number(p.price)]),
    );
    for (const v of j.data.variants) {
      const dtg = v.techniques.find((t) => t.technique_key === 'dtg');
      if (dtg) variants.set(v.id, Number(dtg.discounted_price ?? dtg.price));
    }
    const total = j.paging?.total ?? 0;
    if (offset + 100 >= total) break;
  }
  return { variants, placements };
}

function table(rows) {
  const widths = rows[0].map((_, c) => Math.max(...rows.map((r) => String(r[c]).length)));
  const line = (r) => '| ' + r.map((v, c) => String(v).padEnd(widths[c])).join(' | ') + ' |';
  return [line(rows[0]), '|' + widths.map((w) => '-'.repeat(w + 2)).join('|') + '|', ...rows.slice(1).map(line)].join('\n');
}

async function main() {
  const pricing = loadPricing();
  const placementsFile = JSON.parse(readFileSync(join(REPO, 'apps/functions/src/assets/garment_placements.json'), 'utf8'));
  const stocked = stockedVariants();
  const key = printfulKey();

  const rows = [];
  const failures = [];
  const notes = [];
  for (const [garment, g] of Object.entries(pricing.garments)) {
    const { variants, placements } = await printfulPrices(key, g.printful);
    const markLabel = placementsFile.garments[garment].markLabel;
    const secondSide = placements.back;
    const label = placements[markLabel];
    if (secondSide === undefined || label === undefined) {
      throw new Error(`${garment}: Printful has no price for back or ${markLabel}`);
    }
    const bases = [];
    for (const s of stocked[garment]) {
      const band = bandOf(pricing, garment, s.size);
      if (!band) continue; // not offered
      const base = variants.get(s.variant);
      if (base === undefined) {
        failures.push(`${garment} ${s.colour}/${s.size}: Printful variant ${s.variant} has no AUD DTG price`);
        continue;
      }
      bases.push({ colour: s.colour, size: s.size, band, base });
      for (const sides of ['one', 'both']) {
        const cost = costOf({ base, secondSide, label }, sides);
        rows.push({ ...checkRow(pricing, { garment, size: s.size, sides, cost }), colour: s.colour, band, base, markLabel });
      }
    }
    // A colour dearer than its band's usual tier fails (its margin is checked
    // too, but the schedule assumes one price per band); a cheaper one is noted.
    for (const o of tierOutliers(bases)) {
      const msg = `${garment} ${o.colour}/${o.size}: base A$${o.base.toFixed(2)}, the ${o.band} tier is A$${o.expected.toFixed(2)}`;
      if (o.base > o.expected) failures.push(`${msg} (colour moved to a dearer tier)`);
      else notes.push(`${msg} (cheaper tier; margin only improves)`);
    }
    console.log(
      `${garment}: Printful ${g.printful}, second side +${secondSide.toFixed(2)}, mark label ${markLabel} +${label.toFixed(2)}, ` +
        `${bases.length} stocked colour/size variants`,
    );
  }
  for (const r of rows) if (!r.ok) failures.push(`${r.garment} ${r.colour}/${r.size} ${r.sides}: A$${r.retail} ${r.why} (cost ${r.cost.toFixed(2)})`);

  // Summary: one line per garment / band / sides / cost.
  const groups = new Map();
  for (const r of rows) {
    const k = `${r.garment}|${r.band}|${r.sides}|${r.cost}`;
    if (!groups.has(k)) groups.set(k, { ...r, n: 0 });
    groups.get(k).n++;
  }
  const head = ['Garment', 'Sizes', 'Sides', 'Variants', 'Cost (pre-GST)', 'Rule min', 'Schedule', 'Margin', '%', 'Status'];
  const fmt = (r) => [
    r.garment,
    r.band,
    r.sides === 'one' ? `one (+${r.markLabel})` : 'front & back',
    r.n ?? `${r.colour}/${r.size}`,
    r.cost.toFixed(2),
    r.plainMin.toFixed(2),
    r.retail?.toFixed(2) ?? '—',
    r.margin?.toFixed(2) ?? '—',
    r.percent ? `${Math.round(r.percent * 100)}%` : '—',
    r.ok ? (r.exception ? `ok (exception: ${r.exception})` : 'ok') : `FAIL: ${r.why}`,
  ];
  console.log(`\nSchedule v${pricing.version} (${pricing.currency}) vs Printful live costs, ${new Date().toISOString().slice(0, 10)}`);
  console.log(`Rule: tidyUp(max((cost x ${pricing.rule.gst} + ${pricing.rule.cardFee.fixed} + ${pricing.rule.floorMargin}) / ${(1 - pricing.rule.cardFee.percent).toFixed(3)}, (cost x ${pricing.rule.gst} + ${pricing.rule.cardFee.fixed}) / ${(1 - pricing.rule.cardFee.percent - pricing.rule.floorPercent).toFixed(3)}))\n`);
  console.log(table([head, ...[...groups.values()].map(fmt)]));
  if (verbose) {
    console.log('\nEvery variant:');
    console.log(table([head, ...rows.map((r) => fmt({ ...r, n: undefined }))]));
  }
  console.log(`\nMark-free add-on: +A$${pricing.markFree} (a premium; removing the mark never raises Printful's cost).`);

  if (notes.length) {
    console.log(`\nNotes (${notes.length}):`);
    for (const n of notes) console.log(`  - ${n}`);
  }
  if (failures.length) {
    console.log(`\nFAILED (${failures.length}):`);
    for (const f of failures) console.log(`  - ${f}`);
    process.exit(1);
  }
  console.log('\nAll schedule prices are at or above their minimum.');
}

main().catch((e) => {
  console.error(`\nFailed: ${e.message}`);
  process.exit(2);
});
