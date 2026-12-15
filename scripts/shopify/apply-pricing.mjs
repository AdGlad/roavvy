#!/usr/bin/env node
// M296 (ADR-192): a "Print" option on the garments, priced from pricing.json.
//
//   node scripts/shopify/apply-pricing.mjs <dev|prod>            # dry run
//   node scripts/shopify/apply-pricing.mjs <dev|prod> --apply    # change the store
//
// For "Roavvy Travel Tee", "Roavvy Travel Tank" and "Roavvy Micro-Rib Tank":
//   1. adds the product option "Print" (productOptionsCreate, LEAVE_AS_IS):
//      every existing variant becomes "Front & back";
//   2. creates a "One side" variant per colour and size
//      (productVariantsBulkCreate), copying its front-and-back sibling: 200 g
//      (the M277 shipping-tier counter), not tracked, stocked at the same
//      locations, requiresShipping, taxable, inventory policy, SKU + "-1S";
//   3. sets every variant's price from pricing.json (productVariantsBulkUpdate);
//   4. puts the new variants in the "Roavvy apparel" delivery profile (M277);
//   5. writes apps/functions/src/assets/shopify/variants.<env>.json
//      (garment → colour → size → one|both → variant GID) for the server (M297).
// Publication is product-level: new variants appear on the channels the
// product is already published to (prod: Roavvy Headless only).
//
// Dry run (the default) only reads, and prints the plan: option to add,
// variants to create, price changes old → new, and settings to fix.
// --apply asks you to type the store domain first. Running it again changes
// nothing (it only fills what is missing).

import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createInterface } from 'node:readline/promises';

import { REPO, loadPricing } from '../pricing/pricingRules.mjs';
import {
  BOTH,
  GARMENT_PRODUCTS,
  PRINT_OPTION,
  buildVariantMap,
  incompleteCells,
  planIsEmpty,
  planProduct,
  updateInputs,
} from './applyPricing.mjs';

const STORES = { prod: 'z8utts-zq.myshopify.com', dev: 'roavvy-dev.myshopify.com' };
const APPAREL_PROFILE = 'Roavvy apparel';
const SCOPES = 'read_products,write_products,read_inventory,write_inventory,read_shipping,write_shipping';

const args = process.argv.slice(2);
const env = args.find((a) => !a.startsWith('--'));
const apply = args.includes('--apply');
if (!STORES[env] || args.some((a) => a.startsWith('--') && a !== '--apply')) {
  console.error('Usage: node scripts/shopify/apply-pricing.mjs <dev|prod> [--apply]');
  process.exit(2);
}
const store = STORES[env];

// ── Shopify (via the Shopify CLI), as shipping-tiers.mjs ───────────────────

class ShopifyAuthError extends Error {}

function shopify(query, variables, { mutation = false } = {}) {
  const cliArgs = ['store', 'execute', '-s', store, '--json', '--no-input', '-q', query];
  if (variables) cliArgs.push('--variables', JSON.stringify(variables));
  if (mutation) cliArgs.push('--allow-mutations');
  let out;
  try {
    out = execFileSync('shopify', cliArgs, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 64 << 20 });
  } catch (e) {
    const text = `${e.stdout ?? ''}\n${e.stderr ?? ''}`;
    const parsed = parseCliOutput(e.stdout ?? '');
    const msg = parsed?.error?.tryMessage ?? parsed?.error?.message ?? text.trim().split('\n').slice(-3).join(' ');
    if (/access denied|access scope|auth|login|log in|unauthori|not.*(authenticated|installed)/i.test(text)) {
      throw new ShopifyAuthError(msg);
    }
    throw new Error(`shopify store execute failed: ${msg}`);
  }
  const parsed = parseCliOutput(out);
  if (!parsed) throw new Error(`shopify store execute: unreadable output: ${out.slice(0, 300)}`);
  if (parsed.error) {
    const msg = parsed.error.tryMessage ?? parsed.error.message ?? JSON.stringify(parsed.error);
    if (/access denied|access scope|auth|login|unauthori/i.test(msg)) throw new ShopifyAuthError(msg);
    throw new Error(`shopify store execute: ${msg}`);
  }
  if (parsed.errors?.length) throw new Error(`GraphQL: ${JSON.stringify(parsed.errors)}`);
  return parsed.data;
}

/** The CLI prints progress JSON lines, then one (possibly pretty) document. */
function parseCliOutput(text) {
  const t = text.trim();
  if (!t) return null;
  try {
    return JSON.parse(t);
  } catch {
    // fall through
  }
  const lines = t.split('\n');
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].startsWith('{')) continue;
    try {
      const j = JSON.parse(lines.slice(i).join('\n'));
      if (j && ('data' in j || 'error' in j || 'errors' in j)) return j;
    } catch {
      // not the document's start
    }
  }
  return null;
}

const PRODUCTS_QUERY = `query ApplyPricingProducts {
  products(first: 50) { nodes { id title } }
}`;

const PRODUCT_QUERY = `query ApplyPricingProduct($id: ID!) {
  product(id: $id) {
    id
    title
    options { id name position optionValues { id name hasVariants } }
    variants(first: 250) {
      nodes {
        id
        title
        price
        sku
        taxable
        inventoryPolicy
        selectedOptions { name value }
        inventoryItem {
          id
          sku
          tracked
          requiresShipping
          measurement { weight { unit value } }
          inventoryLevels(first: 10) { nodes { location { id } } }
        }
      }
    }
  }
}`;

const MARK_FREE_QUERY = `query ApplyPricingMarkFree {
  products(first: 5, query: "title:Mark-free*") { nodes { title variants(first: 5) { nodes { id price } } } }
}`;

const PROFILES_QUERY = `query ApplyPricingProfiles {
  deliveryProfiles(first: 10) {
    nodes {
      id
      name
      profileItems(first: 25) { nodes { product { id } variants(first: 250) { nodes { id } } } }
    }
  }
}`;

const OPTIONS_CREATE = `mutation ApplyPricingOption($productId: ID!, $options: [OptionCreateInput!]!) {
  productOptionsCreate(productId: $productId, options: $options, variantStrategy: LEAVE_AS_IS) {
    product { id options { name optionValues { name } } }
    userErrors { field message code }
  }
}`;

const VARIANTS_CREATE = `mutation ApplyPricingCreate($productId: ID!, $variants: [ProductVariantsBulkInput!]!) {
  productVariantsBulkCreate(productId: $productId, variants: $variants) {
    productVariants { id title price }
    userErrors { field message code }
  }
}`;

const VARIANTS_UPDATE = `mutation ApplyPricingUpdate($productId: ID!, $variants: [ProductVariantsBulkInput!]!) {
  productVariantsBulkUpdate(productId: $productId, variants: $variants) {
    productVariants { id price }
    userErrors { field message code }
  }
}`;

const PROFILE_UPDATE = `mutation ApplyPricingProfile($id: ID!, $profile: DeliveryProfileInput!) {
  deliveryProfileUpdate(id: $id, profile: $profile) {
    profile { id }
    userErrors { field message }
  }
}`;

function loadProduct(id) {
  const p = shopify(PRODUCT_QUERY, { id }).product;
  if (p.variants.nodes.length >= 250) throw new Error(`${p.title}: 250+ variants; paginate before applying`);
  return {
    ...p,
    variants: p.variants.nodes.map((v) => ({
      ...v,
      inventoryItem: v.inventoryItem && {
        ...v.inventoryItem,
        locations: v.inventoryItem.inventoryLevels.nodes.map((n) => n.location.id),
      },
    })),
  };
}

function findProducts() {
  const all = shopify(PRODUCTS_QUERY).products.nodes;
  const out = {};
  for (const [garment, title] of Object.entries(GARMENT_PRODUCTS)) {
    const matches = all.filter((p) => p.title === title);
    if (matches.length !== 1) throw new Error(`Expected one product "${title}" in ${store}, found ${matches.length}`);
    out[garment] = matches[0].id;
  }
  return out;
}

/** Apparel variant ids of [productIds] that aren't in the apparel profile. */
function outsideApparel(profiles, products) {
  const apparel = profiles.find((p) => p.name === APPAREL_PROFILE);
  if (!apparel) return { apparel: null, missing: [] };
  const inProfile = new Set(apparel.profileItems.nodes.flatMap((n) => n.variants.nodes.map((v) => v.id)));
  const missing = Object.values(products).flatMap((p) => p.variants.map((v) => v.id).filter((id) => !inProfile.has(id)));
  return { apparel, missing };
}

const check = (payload, what) => {
  const errs = payload?.userErrors ?? [];
  if (errs.length) throw new Error(`${what}: ${JSON.stringify(errs)}`);
  console.log(`  ok: ${what}`);
};

// ── Main ────────────────────────────────────────────────────────────────────

async function main() {
  console.log(`Apply pricing — ${env} (${store})${apply ? ' — APPLY' : ' — dry run, nothing is changed'}\n`);
  const pricing = loadPricing();

  let ids;
  try {
    ids = findProducts();
  } catch (e) {
    if (e instanceof ShopifyAuthError) {
      console.error(`Shopify CLI is not authenticated for ${store}: ${e.message}`);
      console.error(`Authenticate first:\n  shopify store auth -s ${store} --scopes ${SCOPES}`);
      process.exit(3);
    }
    throw e;
  }
  const products = Object.fromEntries(Object.entries(ids).map(([g, id]) => [g, loadProduct(id)]));

  const plans = [];
  for (const [garment, product] of Object.entries(products)) {
    const plan = planProduct(garment, product, pricing);
    plans.push(plan);
    const one = product.variants.length;
    console.log(`${product.title} (${product.id}): ${one} variants now`);
    console.log(`  Print option: ${plan.addOption ? `ADD "${PRINT_OPTION}" (existing variants → "${BOTH}")` : 'present'}`);
    console.log(`  One side variants to create: ${plan.creates.length}${plan.creates.length ? ` → ${one + plan.creates.length} variants` : ''}`);
    const changes = new Map();
    for (const u of plan.priceUpdates) {
      const k = `${u.from} → ${u.to} (${u.label.split(' / ')[2]})`;
      changes.set(k, (changes.get(k) ?? 0) + 1);
    }
    for (const c of plan.creates) {
      const k = `new → ${c.input.price} (one)`;
      changes.set(k, (changes.get(k) ?? 0) + 1);
    }
    for (const [k, n] of changes) console.log(`  price ${k}: ${n} variants`);
    if (plan.settingsUpdates.length) console.log(`  settings to fix on One side variants: ${plan.settingsUpdates.length}`);
    const skus = plan.creates.map((c) => c.input.inventoryItem.sku).filter(Boolean);
    if (plan.creates.length) {
      const locs = new Set(plan.creates.flatMap((c) => (c.input.inventoryQuantities ?? []).map((q) => q.locationId)));
      console.log(`  new variants: ${skus.length} with SKU (e.g. ${skus[0] ?? '—'}), 200 g, not tracked, requiresShipping, locations ${[...locs].join(', ') || '(none)'}`);
    }
    for (const p of plan.problems) console.log(`  PROBLEM: ${p}`);
  }

  try {
    const mf = shopify(MARK_FREE_QUERY).products.nodes;
    for (const p of mf) {
      for (const v of p.variants.nodes) {
        const ok = Number(v.price) === Number(pricing.markFree);
        console.log(`\nMark-free add-on "${p.title}": ${v.price}${ok ? ' (matches pricing.json)' : ` — pricing.json says ${pricing.markFree}; not changed by this script`}`);
      }
    }
    if (mf.length === 0) console.log('\nMark-free add-on: not in this store.');
  } catch (e) {
    console.log(`\nMark-free add-on: not checked (${e.message.slice(0, 120)})`);
  }

  let profiles = null;
  try {
    profiles = shopify(PROFILES_QUERY).deliveryProfiles.nodes;
    const { apparel, missing } = outsideApparel(profiles, products);
    console.log(apparel
      ? `\nDelivery profile "${APPAREL_PROFILE}": ${missing.length} current garment variants outside it${missing.length ? ' (shipping-tiers.mjs moves them)' : ''}`
      : `\nDelivery profile "${APPAREL_PROFILE}": not found`);
  } catch (e) {
    console.log(`\nDelivery profiles: not checked (${e.message.slice(0, 160)})`);
  }

  const problems = plans.flatMap((p) => p.problems);
  if (!apply) {
    console.log(plans.every(planIsEmpty) ? '\nNothing to change.' : '\nDry run only. Re-run with --apply (owner approval for prod) to change the store.');
    return;
  }
  if (problems.length) throw new Error(`Refusing to apply with ${problems.length} problem(s) above.`);

  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const typed = (await rl.question(`\nThis CHANGES ${store}. Type the store domain to continue: `)).trim();
  rl.close();
  if (typed !== store) {
    console.log('Not confirmed; nothing changed.');
    return;
  }

  for (const plan of plans) {
    if (plan.addOption) {
      const r = shopify(OPTIONS_CREATE, { productId: plan.productId, options: [{ name: PRINT_OPTION, values: [{ name: BOTH }] }] }, { mutation: true });
      check(r.productOptionsCreate, `${plan.title}: option "${PRINT_OPTION}" added`);
    }
    for (let i = 0; i < plan.creates.length; i += 100) {
      const chunk = plan.creates.slice(i, i + 100).map((c) => c.input);
      const r = shopify(VARIANTS_CREATE, { productId: plan.productId, variants: chunk }, { mutation: true });
      check(r.productVariantsBulkCreate, `${plan.title}: ${chunk.length} One side variants created`);
    }
    const updates = updateInputs(plan);
    for (let i = 0; i < updates.length; i += 100) {
      const chunk = updates.slice(i, i + 100);
      const r = shopify(VARIANTS_UPDATE, { productId: plan.productId, variants: chunk }, { mutation: true });
      check(r.productVariantsBulkUpdate, `${plan.title}: ${chunk.length} variants priced/fixed`);
    }
  }

  // Fresh state: every variant in the apparel profile, then the server's map.
  const fresh = Object.fromEntries(Object.entries(ids).map(([g, id]) => [g, loadProduct(id)]));
  if (profiles) {
    const { apparel, missing } = outsideApparel(shopify(PROFILES_QUERY).deliveryProfiles.nodes, fresh);
    if (apparel && missing.length) {
      const r = shopify(PROFILE_UPDATE, { id: apparel.id, profile: { variantsToAssociate: missing } }, { mutation: true });
      check(r.deliveryProfileUpdate, `${missing.length} variants moved into "${APPAREL_PROFILE}"`);
    }
  }
  for (const [g, product] of Object.entries(fresh)) {
    const left = planProduct(g, product, pricing);
    if (!planIsEmpty(left)) throw new Error(`${product.title}: still differs from the plan after applying (re-run to see)`);
  }
  const map = buildVariantMap(fresh, store, new Date().toISOString());
  const gaps = incompleteCells(map);
  if (gaps.length) throw new Error(`Variant map incomplete: ${gaps.join(', ')}`);
  const out = join(REPO, `apps/functions/src/assets/shopify/variants.${env}.json`);
  writeFileSync(out, `${JSON.stringify(map, null, 2)}\n`);
  const counts = Object.entries(fresh).map(([g, p]) => `${g} ${p.variants.length}`).join(', ');
  console.log(`\nApplied (${counts}). Wrote ${out}.`);
  console.log('Check a Storefront cart per garment and sides, and shipping for 1–3 items (do not pay).');
}

main().catch((e) => {
  console.error(`\nFailed: ${e.message}`);
  process.exit(1);
});
