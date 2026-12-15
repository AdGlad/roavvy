// M295 (ADR-192): the pricing rule, for the scripts. The functions' copy is
// apps/functions/src/pricing/pricing.ts; both are tested on the same examples
// (scripts/pricing/__tests__/pricingRules.test.mjs, src/__tests__/pricing.test.ts).

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
export const REPO = join(here, '..', '..');
export const PRICING_PATH = join(REPO, 'apps/functions/src/pricing/pricing.json');

export function loadPricing(path = PRICING_PATH) {
  return JSON.parse(readFileSync(path, 'utf8'));
}

export const SIZE_ORDER = ['XS', 'S', 'M', 'L', 'XL', '2XL', '3XL'];

/** The next tidy price (…4.99 / …9.99) at or above [amount]. */
export function tidyUp(amount) {
  const c = Math.ceil(amount * 100 - 1e-6);
  const k = Math.ceil((c + 1) / 500);
  return (k * 500 - 1) / 100;
}

export function minimumPrice(cost, rule, floorMargin = rule.floorMargin) {
  const paid = cost * rule.gst + rule.cardFee.fixed;
  const byMargin = (paid + floorMargin) / (1 - rule.cardFee.percent);
  const byPercent = paid / (1 - rule.cardFee.percent - rule.floorPercent);
  return tidyUp(Math.max(byMargin, byPercent));
}

/** After Printful + GST and card fees, rounded down to the cent. */
export function margin(retail, cost, rule) {
  const fee = retail * rule.cardFee.percent + rule.cardFee.fixed;
  return Math.floor((retail - cost * rule.gst - fee) * 100 + 1e-6) / 100;
}

export function sizeInBand(size, band) {
  if (size === band) return true;
  const [from, to] = band.split('-');
  if (!to) return false;
  const i = SIZE_ORDER.indexOf(size);
  const a = SIZE_ORDER.indexOf(from);
  const b = SIZE_ORDER.indexOf(to);
  return i >= 0 && a >= 0 && b >= 0 && i >= a && i <= b;
}

/** The size band key of [size] for [garment], or null. */
export function bandOf(pricing, garment, size) {
  const g = pricing.garments[garment];
  if (!g) return null;
  return Object.keys(g.sizes).find((band) => sizeInBand(size, band)) ?? null;
}

/** The schedule price ("39.99") or null. */
export function priceFor(pricing, garment, size, sides) {
  const band = bandOf(pricing, garment, size);
  return band ? pricing.garments[garment].sizes[band][sides] ?? null : null;
}

/** The floor margin for garment.sides, honouring a documented exception ("13.00 until M302"). */
export function floorFor(pricing, garment, sides) {
  const ex = pricing.rule.exceptions?.[`${garment}.${sides}`];
  if (ex) {
    const n = Number(String(ex).trim().split(/\s+/)[0]);
    if (Number.isFinite(n)) return { floor: n, exception: String(ex) };
  }
  return { floor: pricing.rule.floorMargin, exception: null };
}

/**
 * Printful's AUD cost of one garment: the base (one print area included),
 * plus the second side for `both`, plus the mark's label for `one`
 * (front-and-back carries the mark in the back file, free).
 */
export function costOf({ base, secondSide, label }, sides) {
  const c = sides === 'both' ? base + secondSide : base + label;
  return Math.round(c * 100) / 100;
}

/**
 * One check row. `ok` is false when the schedule price is below the rule's
 * minimum for this cost (with any documented exception).
 */
export function checkRow(pricing, { garment, size, sides, cost }) {
  const retail = priceFor(pricing, garment, size, sides);
  const { floor, exception } = floorFor(pricing, garment, sides);
  const min = minimumPrice(cost, pricing.rule, floor);
  const plainMin = minimumPrice(cost, pricing.rule);
  if (retail === null) return { garment, size, sides, cost, retail: null, min, plainMin, ok: false, why: 'no schedule price' };
  const r = Number(retail);
  const m = margin(r, cost, pricing.rule);
  return {
    garment,
    size,
    sides,
    cost,
    retail: r,
    min,
    plainMin,
    margin: m,
    percent: m / r,
    exception: r < plainMin ? exception : null,
    ok: r >= min,
    why: r >= min ? '' : `below minimum ${min.toFixed(2)}`,
  };
}

/**
 * Colours whose base price differs from the others in their size band (a
 * colour that moved to another Printful tier). [bases] = [{colour, band, base}].
 */
export function tierOutliers(bases) {
  const byBand = new Map();
  for (const b of bases) {
    if (!byBand.has(b.band)) byBand.set(b.band, []);
    byBand.get(b.band).push(b);
  }
  const out = [];
  for (const [band, list] of byBand) {
    const counts = new Map();
    for (const b of list) counts.set(b.base, (counts.get(b.base) ?? 0) + 1);
    const common = [...counts.entries()].sort((a, b) => b[1] - a[1] || b[0] - a[0])[0][0];
    for (const b of list) if (b.base !== common) out.push({ ...b, band, expected: common });
  }
  return out;
}
