// M277: pure helpers for scripts/shopify/shipping-tiers.mjs (no I/O).
//
// Shopify's Basic plan can't ask Printful for a live rate, so the apparel
// profile charges by weight instead. Every apparel variant weighs exactly
// 200 g in Shopify, which turns the cart weight into an item counter:
//
//   tier i (i = 1..9) covers (200*(i-1), 200*i] g  -> Printful's i-item rate
//   tier 10           covers  > 1800 g             -> Printful's 10-item rate
//                     (or the highest of the ten quotes, if that is higher)
//
// Shopify weight conditions are inclusive (>= and <=), so each tier from the
// second on starts 1 g above the previous tier's maximum. Grams are used so
// the boundaries are exact integers: no float rounding at 600 g.

export const ITEM_GRAMS = 200;
export const MAX_ITEMS = 10;
export const RATE_PREFIX = 'Standard';

/**
 * Printful's `POST /shipping/rates` answer → the STANDARD rate, or null when
 * the destination isn't served.
 */
export function parseStandardRate(json) {
  if (json?.code !== 200 || !Array.isArray(json.result) || json.result.length === 0) return null;
  const std = json.result.find((r) => r.id === 'STANDARD');
  if (!std) return null;
  const amount = Number(std.rate);
  if (!Number.isFinite(amount)) return null;
  return {
    amount,
    currency: std.currency ?? null,
    minDays: Number.isFinite(std.minDeliveryDays) ? std.minDeliveryDays : null,
    maxDays: Number.isFinite(std.maxDeliveryDays) ? std.maxDeliveryDays : null,
  };
}

/** "Standard (4–7 business days)", "Standard (5 business days)" or "Standard". */
export function rateName(minDays, maxDays) {
  const lo = minDays ?? maxDays;
  const hi = maxDays ?? minDays;
  if (lo == null) return RATE_PREFIX;
  if (lo === hi) return `${RATE_PREFIX} (${lo} business day${lo === 1 ? '' : 's'})`;
  return `${RATE_PREFIX} (${Math.min(lo, hi)}–${Math.max(lo, hi)} business days)`;
}

/** Throws unless [rates] is MAX_ITEMS positive amounts. */
export function checkRates(rates, label = 'rates') {
  if (!Array.isArray(rates) || rates.length !== MAX_ITEMS) {
    throw new Error(`${label}: expected ${MAX_ITEMS} rates (1..${MAX_ITEMS} items), got ${rates?.length}`);
  }
  rates.forEach((r, i) => {
    if (!Number.isFinite(r) || r <= 0) throw new Error(`${label}: rate for ${i + 1} item(s) is ${r}`);
  });
}

/**
 * Item counts whose Printful rate is LOWER than the count before it (Printful
 * repacks large orders, e.g. AU 2026-12-14: 9 items A$26.09, 10 items A$24.39).
 * Not an error: each tier charges exactly Printful's rate for its count. It is
 * reported so the owner can see it.
 */
export function rateDips(rates) {
  const dips = [];
  for (let i = 1; i < rates.length; i++) {
    if (rates[i] < rates[i - 1]) dips.push({ items: i + 1, amount: rates[i], previous: rates[i - 1] });
  }
  return dips;
}

/**
 * The weight tiers for one zone: [{items, minGrams, maxGrams|null, amount}].
 * `items` is the item count the tier stands for; the last one is "10+".
 *
 * Tiers 1..9 charge Printful's rate for exactly that count. The open-ended
 * last tier also covers 11+ items, whose Printful rate we don't know, so it
 * charges the highest of the ten quotes: Printful's 10-item rate whenever the
 * rates rise with the count, and never below any quoted count otherwise.
 */
export function buildTiers(rates) {
  checkRates(rates);
  const cap = Math.max(...rates);
  return rates.map((amount, idx) => {
    const items = idx + 1;
    const last = items === MAX_ITEMS;
    return {
      items,
      minGrams: idx === 0 ? 0 : ITEM_GRAMS * idx + 1,
      maxGrams: last ? null : ITEM_GRAMS * items,
      amount: round2(last ? cap : amount),
      openEnded: last,
    };
  });
}

/**
 * One zone can hold several countries; Shopify charges them all the same.
 * Merge per-country quotes into one: the highest rate at each item count (so
 * no country is undercharged) and the widest delivery window.
 *
 * quotes: { [countryCode]: { rates: number[10], minDays, maxDays } }
 */
export function mergeZoneQuotes(quotes) {
  const entries = Object.entries(quotes);
  if (entries.length === 0) throw new Error('mergeZoneQuotes: no countries');
  for (const [cc, q] of entries) checkRates(q.rates, cc);
  const rates = Array.from({ length: MAX_ITEMS }, (_, i) => Math.max(...entries.map(([, q]) => q.rates[i])));
  const mins = entries.map(([, q]) => q.minDays).filter((d) => d != null);
  const maxs = entries.map(([, q]) => q.maxDays).filter((d) => d != null);
  const spread = Math.max(...entries.map(([, q]) => q.rates[0])) - Math.min(...entries.map(([, q]) => q.rates[0]));
  return {
    rates,
    minDays: mins.length ? Math.min(...mins) : null,
    maxDays: maxs.length ? Math.max(...maxs) : null,
    countries: entries.map(([cc]) => cc),
    // Countries whose 1-item rates differ: one zone overcharges the cheaper ones.
    mixed: entries.length > 1 && spread > 0.005,
  };
}

/**
 * Shopify `DeliveryMethodDefinitionInput`s for one zone.
 * quote: { rates: number[10], minDays, maxDays }, currencyCode: e.g. "AUD".
 */
export function buildMethodDefinitions(quote, currencyCode) {
  if (!currencyCode) throw new Error('buildMethodDefinitions: currencyCode required');
  const name = rateName(quote.minDays, quote.maxDays);
  return buildTiers(quote.rates).map((t) => {
    const conditions = [];
    if (t.minGrams > 0) {
      conditions.push({
        criteria: { unit: 'GRAMS', value: t.minGrams },
        operator: 'GREATER_THAN_OR_EQUAL_TO',
      });
    }
    if (t.maxGrams != null) {
      conditions.push({
        criteria: { unit: 'GRAMS', value: t.maxGrams },
        operator: 'LESS_THAN_OR_EQUAL_TO',
      });
    }
    return {
      name,
      active: true,
      rateDefinition: { price: { amount: t.amount.toFixed(2), currencyCode } },
      weightConditionsToCreate: conditions,
    };
  });
}

/** The `DeliveryProfileInput` that replaces a zone's method definitions. */
export function buildZoneReplacementInput({ locationGroupId, zones }) {
  // zones: [{ zoneId, oldMethodIds: string[], methods: DeliveryMethodDefinitionInput[] }]
  return {
    locationGroupsToUpdate: [
      {
        id: locationGroupId,
        zonesToUpdate: zones.map((z) => ({ id: z.zoneId, methodDefinitionsToCreate: z.methods })),
      },
    ],
    methodDefinitionsToDelete: zones.flatMap((z) => z.oldMethodIds),
  };
}

// ── Reading the current Shopify setup ───────────────────────────────────────

const GRAMS_PER = { GRAMS: 1, KILOGRAMS: 1000, OUNCES: 28.349523125, POUNDS: 453.59237 };

export function toGrams(weight) {
  const per = GRAMS_PER[weight?.unit];
  if (per == null || !Number.isFinite(Number(weight?.value))) return null;
  return Number(weight.value) * per;
}

/** Does a Shopify method definition apply to a cart of [grams]? */
export function methodMatchesWeight(method, grams) {
  if (method.active === false) return false;
  for (const c of method.methodConditions ?? []) {
    if (c.field !== 'TOTAL_WEIGHT') continue; // price conditions: assume met
    const limit = toGrams(c.conditionCriteria);
    if (limit == null) continue;
    if (c.operator === 'GREATER_THAN_OR_EQUAL_TO' && grams < limit - 1e-6) return false;
    if (c.operator === 'LESS_THAN_OR_EQUAL_TO' && grams > limit + 1e-6) return false;
  }
  return true;
}

/**
 * The rate Shopify would offer for [grams] in a zone: the cheapest matching
 * fixed-price method (the buyer picks the cheapest), or null.
 * Returns { amount, currencyCode, name } or { calculated: true, name }.
 */
export function currentRateFor(methods, grams) {
  let best = null;
  for (const m of methods ?? []) {
    if (!methodMatchesWeight(m, grams)) continue;
    const price = m.rateProvider?.price;
    if (!price) {
      if (!best) best = { calculated: true, name: m.name };
      continue;
    }
    const amount = Number(price.amount);
    if (!best || best.calculated || amount < best.amount) {
      best = { amount, currencyCode: price.currencyCode, name: m.name };
    }
  }
  return best;
}

export function formatRate(r) {
  if (!r) return '—';
  if (r.calculated) return 'calculated';
  return `${r.currencyCode} ${r.amount.toFixed(2)}`;
}

/** Country codes of a zone (skips "rest of world"). */
export function zoneCountries(zone) {
  return (zone?.countries ?? [])
    .map((c) => c.code)
    .filter((code) => code && !code.restOfWorld && code.countryCode)
    .map((code) => code.countryCode);
}

// ── Classifying products ────────────────────────────────────────────────────

const APPAREL = /\b(t-?shirts?|tees?|tank( top)?s?|racerback)\b/i;
const NOT_APPAREL = /\b(posters?|mugs?|stickers?)\b/i;
const MARK_FREE = /mark[- ]?free/i;

export function isMarkFreeTitle(title) {
  return MARK_FREE.test(title ?? '');
}

export function isApparelTitle(title) {
  const t = title ?? '';
  return !isMarkFreeTitle(t) && APPAREL.test(t) && !NOT_APPAREL.test(t);
}

function round2(n) {
  return Math.round(n * 100) / 100;
}
