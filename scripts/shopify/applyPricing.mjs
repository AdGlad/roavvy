// M296 (ADR-192): pure planning for apply-pricing.mjs. No I/O here, so the
// rules are unit-tested (scripts/shopify/__tests__/applyPricing.test.mjs).

import { priceFor } from '../pricing/pricingRules.mjs';

export const GARMENT_PRODUCTS = {
  tee: 'Roavvy Travel Tee',
  tank: 'Roavvy Travel Tank',
  rib: 'Roavvy Micro-Rib Tank',
};

export const PRINT_OPTION = 'Print';
export const BOTH = 'Front & back';
export const ONE = 'One side';
export const SIDES_BY_VALUE = { [BOTH]: 'both', [ONE]: 'one' };
export const ITEM_GRAMS = 200;
export const ONE_SIDE_SKU_SUFFIX = '-1S';

const COLOUR_NAMES = ['Color', 'Colour'];

/** Grams from a Shopify weight, or null. */
export function grams(weight) {
  if (!weight) return null;
  const f = { GRAMS: 1, KILOGRAMS: 1000, OUNCES: 28.349523125, POUNDS: 453.59237 }[weight.unit];
  return f ? weight.value * f : null;
}

/**
 * The (colour, size, sides) of a variant. A variant without a Print option
 * value is the existing front-and-back variant.
 */
export function variantKey(variant) {
  const opt = Object.fromEntries((variant.selectedOptions ?? []).map((o) => [o.name, o.value]));
  const colourName = COLOUR_NAMES.find((n) => n in opt);
  const print = opt[PRINT_OPTION];
  return {
    colour: colourName ? opt[colourName] : null,
    colourOption: colourName ?? null,
    size: opt.Size ?? null,
    sides: print === undefined ? 'both' : SIDES_BY_VALUE[print] ?? null,
  };
}

/** True when the variant's inventory settings match the apparel rules (M277). */
function settingsProblems(v) {
  const out = [];
  const g = grams(v.inventoryItem?.measurement?.weight);
  if (g === null || Math.abs(g - ITEM_GRAMS) > 0.5) out.push(`weight ${g ?? '?'} g`);
  if (v.inventoryItem?.tracked !== false) out.push('inventory tracked');
  if (v.inventoryItem?.requiresShipping !== true) out.push('requiresShipping false');
  return out;
}

/**
 * The plan for one product:
 * - `addOption`: the Print option is missing (it's created with
 *   "Front & back", which every existing variant takes);
 * - `creates`: productVariantsBulkCreate inputs for the missing One side
 *   variants, copying their front-and-back sibling's settings;
 * - `priceUpdates` / `settingsUpdates`: productVariantsBulkUpdate inputs;
 * - `problems`: what can't be planned (unknown size, Print value, …).
 */
export function planProduct(garment, product, pricing) {
  const plan = { garment, productId: product.id, title: product.title, addOption: false, creates: [], priceUpdates: [], settingsUpdates: [], problems: [] };
  const printOption = (product.options ?? []).find((o) => o.name === PRINT_OPTION);
  plan.addOption = !printOption;

  const cells = new Map(); // colour|size → { both, one }
  for (const v of product.variants) {
    const k = variantKey(v);
    if (!k.colour || !k.size || !k.sides) {
      plan.problems.push(`${v.id} (${v.title}): unknown colour/size/print`);
      continue;
    }
    const id = `${k.colour}|${k.size}`;
    if (!cells.has(id)) cells.set(id, { colour: k.colour, colourOption: k.colourOption, size: k.size });
    const cell = cells.get(id);
    if (cell[k.sides]) plan.problems.push(`${k.colour}/${k.size}/${k.sides}: two variants (${cell[k.sides].id}, ${v.id})`);
    cell[k.sides] = v;
  }

  for (const cell of cells.values()) {
    for (const sides of ['both', 'one']) {
      const price = priceFor(pricing, garment, cell.size, sides);
      if (price === null) {
        plan.problems.push(`${cell.colour}/${cell.size}: no ${sides} price in pricing.json`);
        continue;
      }
      const v = cell[sides];
      if (v) {
        if (Number(v.price) !== Number(price)) {
          plan.priceUpdates.push({ id: v.id, label: `${cell.colour} / ${cell.size} / ${sides}`, from: v.price, to: price });
        }
        if (sides === 'one') {
          const issues = settingsProblems(v);
          if (issues.length) plan.settingsUpdates.push({ id: v.id, label: `${cell.colour} / ${cell.size} / one`, issues });
        }
        continue;
      }
      if (sides === 'both') {
        plan.problems.push(`${cell.colour}/${cell.size}: no front-and-back variant to copy`);
        continue;
      }
      plan.creates.push(oneSideInput(cell, cell.both, price));
    }
  }
  return plan;
}

/** productVariantsBulkCreate input for a One side variant, from its sibling. */
export function oneSideInput(cell, sibling, price) {
  const sku = sibling.inventoryItem?.sku ?? sibling.sku ?? null;
  const locations = sibling.inventoryItem?.locations ?? [];
  return {
    label: `${cell.colour} / ${cell.size} / one`,
    input: {
      optionValues: [
        { optionName: cell.colourOption ?? 'Color', name: cell.colour },
        { optionName: 'Size', name: cell.size },
        { optionName: PRINT_OPTION, name: ONE },
      ],
      price,
      taxable: sibling.taxable ?? true,
      inventoryPolicy: sibling.inventoryPolicy ?? 'CONTINUE',
      inventoryItem: {
        ...(sku ? { sku: `${sku}${ONE_SIDE_SKU_SUFFIX}` } : {}),
        tracked: false,
        requiresShipping: true,
        measurement: { weight: { value: ITEM_GRAMS, unit: 'GRAMS' } },
      },
      // Stocked at the sibling's locations only (not tracked, so no count).
      ...(locations.length ? { inventoryQuantities: locations.map((locationId) => ({ locationId, availableQuantity: 0 })) } : {}),
    },
  };
}

/** productVariantsBulkUpdate inputs from a plan (prices and settings). */
export function updateInputs(plan) {
  const byId = new Map();
  for (const u of plan.priceUpdates) byId.set(u.id, { id: u.id, price: u.to });
  for (const s of plan.settingsUpdates) {
    byId.set(s.id, {
      ...(byId.get(s.id) ?? { id: s.id }),
      inventoryItem: { tracked: false, requiresShipping: true, measurement: { weight: { value: ITEM_GRAMS, unit: 'GRAMS' } } },
    });
  }
  return [...byId.values()];
}

/** True when nothing would change. */
export function planIsEmpty(plan) {
  return !plan.addOption && plan.creates.length === 0 && plan.priceUpdates.length === 0 && plan.settingsUpdates.length === 0;
}

/**
 * The server's map (variants.<env>.json): garment → colour → size → sides →
 * variant GID. Products are { garment: product } with fresh variants.
 */
export function buildVariantMap(products, store, generatedAt) {
  const garments = {};
  for (const [garment, product] of Object.entries(products)) {
    const g = (garments[garment] = {});
    for (const v of product.variants) {
      const k = variantKey(v);
      if (!k.colour || !k.size || !k.sides) continue;
      g[k.colour] ??= {};
      g[k.colour][k.size] ??= {};
      g[k.colour][k.size][k.sides] = v.id;
    }
  }
  return {
    _about: 'M296/M297 (ADR-192): the priced Shopify variant per garment, colour, size and printed sides. Written by scripts/shopify/apply-pricing.mjs; read by apps/functions/src/pricedVariant.ts. Do not edit by hand.',
    store,
    generatedAt,
    garments,
  };
}

/** Combinations in [map] without both a one-side and a front-and-back variant. */
export function incompleteCells(map) {
  const out = [];
  for (const [garment, colours] of Object.entries(map.garments ?? {})) {
    for (const [colour, sizes] of Object.entries(colours)) {
      for (const [size, sides] of Object.entries(sizes)) {
        if (!sides.one || !sides.both) out.push(`${garment} ${colour}/${size}`);
      }
    }
  }
  return out;
}
