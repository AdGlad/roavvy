#!/usr/bin/env node
// M259: checks apps/functions/src/assets/garment_placements.json against
// Printful's catalogue, so a Printful change to what a garment prints shows up.
//
// Run by hand from the repo root:
//   node scripts/check_printful_placements.mjs
//
// The Printful key is read at runtime from Secret Manager (roavvy-dev) via
// gcloud, or from PRINTFUL_API_KEY when set. It is never printed.
// Exits 1 when anything differs.

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const fixture = JSON.parse(
  readFileSync(join(root, 'apps/functions/src/assets/garment_placements.json'), 'utf8'),
);

function apiKey() {
  if (process.env.PRINTFUL_API_KEY) return process.env.PRINTFUL_API_KEY.trim();
  return execFileSync(
    'gcloud',
    ['secrets', 'versions', 'access', 'latest', '--secret', 'PRINTFUL_API_KEY', '--project', 'roavvy-dev'],
    { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
  ).trim();
}

const key = apiKey();

async function get(path) {
  const res = await fetch(`https://api.printful.com${path}`, {
    headers: { Authorization: `Bearer ${key}` },
  });
  if (!res.ok) throw new Error(`GET ${path} → HTTP ${res.status}`);
  return res.json();
}

const FACES = ['front', 'back'];
const LABELS = ['label_inside', 'label_outside'];
const near = (a, b) => Math.abs(a - b) < 0.01;
const fmt = (w, h) => `${w}x${h}`;

let differences = 0;
function differ(garment, what) {
  differences++;
  console.log(`  DIFF ${garment}: ${what}`);
}

for (const [garment, want] of Object.entries(fixture.garments)) {
  const id = want.printfulProductId;
  console.log(`${garment} (Printful ${id})`);

  // ── Mockup-generator printfiles: placements and their file sizes ──────────
  const pf = (await get(`/mockup-generator/printfiles/${id}`)).result;
  const available = Object.keys(pf.available_placements ?? {});
  const files = new Map((pf.printfiles ?? []).map((f) => [f.printfile_id, f]));

  // Every variant's placement → printfile, as inches. Each must agree.
  const perPlacement = new Map(); // placement → Set of "WxH"
  for (const v of pf.variant_printfiles ?? []) {
    for (const [placement, fileId] of Object.entries(v.placements ?? {})) {
      const f = files.get(fileId);
      if (!f) continue;
      const inches = fmt(+(f.width / f.dpi).toFixed(2), +(f.height / f.dpi).toFixed(2));
      if (!perPlacement.has(placement)) perPlacement.set(placement, new Set());
      perPlacement.get(placement).add(inches);
    }
  }
  const variants = (pf.variant_printfiles ?? []).length;

  // ── v2 catalogue: the placements the product offers ───────────────────────
  const v2 = (await get(`/v2/catalog-products/${id}`)).data ?? {};
  const v2Placements = new Set((v2.placements ?? []).map((p) => p.placement));

  for (const face of FACES) {
    const wantArea = want.faces[face];
    const has = available.includes(face) && v2Placements.has(face);
    const sizes = [...(perPlacement.get(face) ?? [])];
    if (!wantArea) {
      if (has) differ(garment, `Printful now prints a ${face} (${sizes.join(', ')}); the fixture has none`);
      else console.log(`  ${face}: none (as fixture)`);
      continue;
    }
    if (!has) {
      differ(garment, `the fixture has a ${face}, Printful doesn't (printfiles: ${available.includes(face)}, v2: ${v2Placements.has(face)})`);
      continue;
    }
    if (sizes.length !== 1) {
      differ(garment, `${face} differs across variants: ${sizes.join(', ')}`);
      continue;
    }
    const [w, h] = sizes[0].split('x').map(Number);
    if (near(w, wantArea.width) && near(h, wantArea.height)) {
      console.log(`  ${face}: ${sizes[0]} in, ${variants} variants (as fixture)`);
    } else {
      differ(garment, `${face} is ${sizes[0]} in; fixture ${fmt(wantArea.width, wantArea.height)}`);
    }
  }

  for (const label of LABELS) {
    const has = available.includes(label) && v2Placements.has(label);
    const inFixture = want.labels.includes(label);
    if (has !== inFixture) {
      differ(garment, `${label}: Printful ${has ? 'has' : 'lacks'} it; the fixture ${inFixture ? 'has' : 'lacks'} it`);
    } else {
      console.log(`  ${label}: ${has ? 'yes' : 'no'} (as fixture)`);
    }
  }
  if (!available.includes(want.markLabel)) {
    differ(garment, `the mark label ${want.markLabel} isn't offered`);
  }
}

console.log(differences === 0 ? '\nOK: the fixture matches Printful.' : `\n${differences} difference(s).`);
process.exit(differences === 0 ? 0 : 1);
