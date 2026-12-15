// M297 (ADR-192): the server picks the priced Shopify variant.
//
// A design is charged for what it prints. The variant put in the Shopify
// cart is looked up from (garment, colour, size, sides) in
// `assets/shopify/variants.<env>.json`, written by
// scripts/shopify/apply-pricing.mjs (M296). `sides` comes from the stored
// print files (pricing.sidesOf), never from the request.
//
// Until a store has been through M296 its map doesn't exist (prod, for now),
// and a combination the map lacks is logged: either way the cart falls back
// to the existing variant, exactly as before M297. Pricing only chooses the
// Shopify variant: Printful orders, print files, the mark and mockups are
// built from the merch_config and are untouched.

import { readFileSync } from 'fs';
import * as path from 'path';

import devGidMap from './assets/shopify/prod_to_dev_gids.json';
import { Garment, RIB_STORE_GIDS, TANK_STORE_GIDS, isRibKey, isTankKey } from './garments';
import type { Sides } from './pricing/pricing';

export type VariantCells = Record<string, Record<string, Partial<Record<Sides, string>>>>;
export type VariantMap = { store?: string; garments: Partial<Record<Garment, VariantCells>> };

export type Cell = { garment: Garment; colour: string; size: string };

const TEE_LABELS: Record<string, string> = devGidMap.labels;

/**
 * The (garment, colour, size) of a canonical variant id: a prod tee GID, or
 * a `roavvy:tank:` / `roavvy:rib:` key. Null for anything else (posters).
 */
export function cellOf(canonicalId: string): Cell | null {
  if (isTankKey(canonicalId) || isRibKey(canonicalId)) {
    const [, kind, colour, size] = canonicalId.split(':');
    if (!colour || !size) return null;
    return { garment: kind === 'tank' ? 'tank' : 'rib', colour, size };
  }
  const label = TEE_LABELS[canonicalId];
  if (!label) return null;
  const [colour, size] = label.split(' / ').map((s) => s.trim());
  return colour && size ? { garment: 'tee', colour, size } : null;
}

/** Every (garment, colour, size) the functions sell, with its canonical id. */
export function knownCells(): Array<Cell & { canonicalId: string }> {
  const ids = [
    ...Object.keys(TEE_LABELS),
    ...Object.keys(TANK_STORE_GIDS.prod),
    ...Object.keys(RIB_STORE_GIDS.prod),
  ];
  return ids.flatMap((id) => {
    const c = cellOf(id);
    return c ? [{ ...c, canonicalId: id }] : [];
  });
}

/** The map's variant for [cell] and [sides], or null. */
export function mapLookup(map: VariantMap | null, cell: Cell, sides: Sides): string | null {
  return map?.garments?.[cell.garment]?.[cell.colour]?.[cell.size]?.[sides] ?? null;
}

/** The known combinations [map] lacks ("tee Black/S one"). */
export function missingCombinations(map: VariantMap): string[] {
  const out: string[] = [];
  for (const c of knownCells()) {
    for (const sides of ['one', 'both'] as Sides[]) {
      if (!mapLookup(map, c, sides)) out.push(`${c.garment} ${c.colour}/${c.size} ${sides}`);
    }
  }
  return out;
}

/**
 * Reads `variants.<env>.json` next to this file's assets, or null when the
 * store has none yet. A combination it lacks is logged once.
 */
export function loadVariantMap(
  env: 'dev' | 'prod',
  dir: string = path.join(__dirname, 'assets', 'shopify'),
  warn: (msg: string) => void = (m) => console.warn(m),
): VariantMap | null {
  let text: string | undefined;
  try {
    text = readFileSync(path.join(dir, `variants.${env}.json`), 'utf8');
  } catch {
    text = undefined;
  }
  if (typeof text !== 'string') {
    warn(`[pricing] no variants.${env}.json: carts use the existing variants (M296 not applied to ${env})`);
    return null;
  }
  try {
    const map = JSON.parse(text) as VariantMap;
    const missing = missingCombinations(map);
    if (missing.length) warn(`[pricing] variants.${env}.json lacks ${missing.length} combinations: ${missing.slice(0, 10).join(', ')}${missing.length > 10 ? ', …' : ''}`);
    return map;
  } catch (e) {
    warn(`[pricing] variants.${env}.json unreadable (${e}): carts use the existing variants`);
    return null;
  }
}

/**
 * The Shopify variant to charge for a design of [canonicalId] printing
 * [sides]: the map's priced variant, or — when the store has no map, or the
 * map lacks the combination (logged) — [fallback], the existing variant.
 * Null only when neither exists (the product isn't sold in this store).
 */
export function resolveCartVariant(
  map: VariantMap | null,
  canonicalId: string,
  sides: Sides,
  fallback: (canonicalId: string) => string | null,
  warn: (msg: string) => void = (m) => console.warn(m),
): string | null {
  if (map) {
    const cell = cellOf(canonicalId);
    const gid = cell ? mapLookup(map, cell, sides) : null;
    if (gid) return gid;
    if (cell) warn(`[pricing] no ${sides} variant for ${cell.garment} ${cell.colour}/${cell.size}; using the existing variant`);
  }
  return fallback(canonicalId);
}

// ── The price table (getMerchPrices) ─────────────────────────────────────────

export type Money = { amount: string; currencyCode: string };

/** garment → sides → size → variant GID to read the price from. */
export type PriceProbe = { garment: Garment; size: string; sides: Sides; gid: string };

/**
 * The variants whose prices make the table: one colour per garment (colour
 * never changes the price, ADR-192), every size, both sides. Without a map
 * (or for a missing combination) both sides read the existing variant, which
 * is what the store charges until M296 is applied there.
 */
export function priceProbes(map: VariantMap | null, fallback: (canonicalId: string) => string | null): PriceProbe[] {
  const out: PriceProbe[] = [];
  const firstColour = new Map<Garment, string>();
  for (const c of knownCells()) {
    if (!firstColour.has(c.garment)) firstColour.set(c.garment, c.colour);
    if (firstColour.get(c.garment) !== c.colour) continue;
    for (const sides of ['one', 'both'] as Sides[]) {
      const gid = mapLookup(map, c, sides) ?? fallback(c.canonicalId);
      if (gid) out.push({ garment: c.garment, size: c.size, sides, gid });
    }
  }
  return out;
}

export type PriceTable = {
  currency: string | null;
  garments: Partial<Record<Garment, Record<Sides, Record<string, string>>>>;
  markFree: string | null;
};

/**
 * The table from the Storefront prices of [probes] ([prices]: GID → Money in
 * the buyer's currency). A garment with no price in this store is left out.
 */
export function buildPriceTable(probes: PriceProbe[], prices: Map<string, Money>, markFree: Money | null): PriceTable {
  const garments: PriceTable['garments'] = {};
  let currency: string | null = null;
  for (const p of probes) {
    const m = prices.get(p.gid);
    if (!m) continue;
    currency ??= m.currencyCode;
    if (m.currencyCode !== currency) continue;
    const g = (garments[p.garment] ??= { one: {}, both: {} });
    g[p.sides][p.size] = m.amount;
  }
  return {
    currency,
    garments,
    markFree: markFree && (!currency || markFree.currencyCode === currency) ? markFree.amount : null,
  };
}

/** The lowest front-and-back price of [garment] (the old "from" fields), or null. */
export function lowestBothPrice(table: PriceTable, garment: Garment): Money | null {
  const both = table.garments[garment]?.both;
  if (!both || !table.currency) return null;
  const amounts = Object.values(both).map(Number).filter(Number.isFinite);
  if (!amounts.length) return null;
  const min = Object.values(both).reduce((a, b) => (Number(b) < Number(a) ? b : a));
  return { amount: min, currencyCode: table.currency };
}
