// M295 (ADR-192): the pricing rule and schedule.
//
// `pricing.json` says what every option costs the buyer, in AUD. The rule
// that the schedule must satisfy is here as pure helpers, so the functions,
// the tests and scripts/pricing/check-margins.mjs agree. The script keeps its
// own copy of these few lines (scripts/pricing/pricingRules.mjs); both are
// tested against the same examples.

import schedule from './pricing.json';
import type { Garment } from '../garments';

export type Sides = 'one' | 'both';

export type PricingSchedule = typeof schedule;
export const PRICING: PricingSchedule = schedule;

/** Sizes in order, so a band like "S-XL" can be expanded. */
export const SIZE_ORDER = ['XS', 'S', 'M', 'L', 'XL', '2XL', '3XL'] as const;

/**
 * The next tidy price at or above [amount]: A$…4.99 or A$…9.99.
 * 33.38 → 34.99, 42.73 → 44.99, 49.93 → 49.99, 50.00 → 54.99.
 */
export function tidyUp(amount: number): number {
  // Tidy prices are 5k − 0.01; the smallest k with 5k − 0.01 ≥ amount.
  const c = Math.ceil(amount * 100 - 1e-6);
  const k = Math.ceil((c + 1) / 500);
  return (k * 500 - 1) / 100;
}

/** The rule's inputs (pricing.json `rule`). */
export type Rule = {
  gst: number;
  floorMargin: number;
  floorPercent: number;
  cardFee: { percent: number; fixed: number };
};

export const RULE: Rule = schedule.rule;

/**
 * The lowest tidy price that earns the floor on [cost] (Printful's price
 * before GST): A$[floorMargin] and [floorPercent] of the price, after GST and
 * card fees.
 */
export function minimumPrice(cost: number, rule: Rule = RULE, floorMargin = rule.floorMargin): number {
  const paid = cost * rule.gst + rule.cardFee.fixed;
  const byMargin = (paid + floorMargin) / (1 - rule.cardFee.percent);
  const byPercent = paid / (1 - rule.cardFee.percent - rule.floorPercent);
  return tidyUp(Math.max(byMargin, byPercent));
}

/**
 * What Roavvy keeps from [retail] on [cost]: after Printful + GST and card
 * fees, rounded down to the cent (conservative).
 */
export function margin(retail: number, cost: number, rule: Rule = RULE): number {
  const fee = retail * rule.cardFee.percent + rule.cardFee.fixed;
  return Math.floor((retail - cost * rule.gst - fee) * 100 + 1e-6) / 100;
}

/** Whether [size] falls in the schedule's band [band] ("2XL" or "S-XL"). */
export function sizeInBand(size: string, band: string): boolean {
  if (size === band) return true;
  const [from, to] = band.split('-');
  if (!to) return false;
  const order = SIZE_ORDER as readonly string[];
  const i = order.indexOf(size);
  const a = order.indexOf(from);
  const b = order.indexOf(to);
  return i >= 0 && a >= 0 && b >= 0 && i >= a && i <= b;
}

/**
 * The schedule price (AUD string, e.g. "39.99") for [garment] in [size] with
 * [sides] printed, or null when the schedule doesn't offer that size.
 */
export function priceFor(garment: Garment, size: string, sides: Sides, s: PricingSchedule = schedule): string | null {
  const g = (s.garments as Record<string, { sizes: Record<string, Record<Sides, string>> }>)[garment];
  if (!g) return null;
  for (const [band, prices] of Object.entries(g.sizes)) {
    if (sizeInBand(size, band)) return prices[sides] ?? null;
  }
  return null;
}

/** The print-file fields of a merch_config. */
export type PrintFilesOf = {
  frontPrintFileStoragePath?: string | null;
  backPrintFileStoragePath?: string | null;
};

/**
 * How many sides a design prints, from its stored print files: `both` when
 * the front AND the back file exist, otherwise `one`. The Roavvy mark's label
 * file never counts. Never taken from the request.
 */
export function sidesOf(config: PrintFilesOf): Sides {
  return config.frontPrintFileStoragePath && config.backPrintFileStoragePath ? 'both' : 'one';
}
