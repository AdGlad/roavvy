#!/usr/bin/env node
// M277: shipping tiers in Shopify that mirror Printful's multi-item rates.
//
//   node scripts/shopify/shipping-tiers.mjs <dev|prod>            # dry run
//   node scripts/shopify/shipping-tiers.mjs prod --countries=AU,GB,NZ
//   node scripts/shopify/shipping-tiers.mjs <dev|prod> --apply    # change the store
//
// Dry run (the default) only reads: Printful `POST /shipping/rates` for 1..10
// tees per sold country, and Shopify Admin queries through the Shopify CLI.
// Sold countries = the Storefront's Markets countries (as getShippingQuote
// reads them) that sit in a "Roavvy apparel" zone; --countries overrides.
// It prints the current rate vs. the proposed tier for every item count.
//
// --apply (owner-approved only) then, in this order:
//   1. moves every apparel variant into the "Roavvy apparel" profile;
//   2. sets every apparel variant's weight to 200 g (the item counter);
//   3. sets the mark-free add-on to requiresShipping: false;
//   4. replaces each apparel zone's method definitions with the 10 tiers.
// It asks you to type the store domain before changing anything.
//
// Secrets: the Printful key is read from Secret Manager (roavvy-<env>) via
// gcloud, or from PRINTFUL_API_KEY when set. It is never printed.
// Re-run whenever Printful changes its shipping prices.

import { execFileSync } from 'node:child_process';
import { createInterface } from 'node:readline/promises';

import {
  ITEM_GRAMS,
  MAX_ITEMS,
  buildMethodDefinitions,
  buildZoneReplacementInput,
  currentRateFor,
  formatRate,
  isApparelTitle,
  isMarkFreeTitle,
  mergeZoneQuotes,
  rateDips,
  parseStandardRate,
  zoneCountries,
} from './shippingTiers.mjs';

const STORES = { prod: 'z8utts-zq.myshopify.com', dev: 'roavvy-dev.myshopify.com' };
const APPAREL_PROFILE = 'Roavvy apparel';
const QUOTE_VARIANT = 4017; // Printful: Bella+Canvas 3001 Black / M
const STATES = { US: 'NY', CA: 'ON', AU: 'NSW', JP: '13', BR: 'SP', MX: 'CMX', IN: 'MH', AE: 'DU' };
const SCOPES = 'read_shipping,write_shipping,read_products,write_products,read_inventory,write_inventory';

// ── Arguments ───────────────────────────────────────────────────────────────

const args = process.argv.slice(2);
const env = args.find((a) => !a.startsWith('--'));
const apply = args.includes('--apply');
const countriesArg = args.find((a) => a.startsWith('--countries='));
const onlyCountries = countriesArg
  ? countriesArg.slice('--countries='.length).split(',').map((c) => c.trim().toUpperCase()).filter(Boolean)
  : null;
if (!STORES[env] || args.some((a) => a.startsWith('--') && a !== '--apply' && a !== countriesArg)) {
  console.error('Usage: node scripts/shopify/shipping-tiers.mjs <dev|prod> [--countries=AU,GB,NZ] [--apply]');
  process.exit(2);
}
const store = STORES[env];

// ── Shopify (via the Shopify CLI) ───────────────────────────────────────────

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
    const msg = parsed?.error?.message ?? text.trim().split('\n').slice(-3).join(' ');
    if (/auth|login|log in|token|unauthori|not.*(authenticated|installed)|scope/i.test(text)) {
      throw new ShopifyAuthError(msg);
    }
    throw new Error(`shopify store execute failed: ${msg}`);
  }
  const parsed = parseCliOutput(out);
  if (!parsed) throw new Error(`shopify store execute: unreadable output: ${out.slice(0, 300)}`);
  if (parsed.error) {
    const msg = parsed.error.message ?? JSON.stringify(parsed.error);
    if (/auth|login|token|unauthori|scope/i.test(msg)) throw new ShopifyAuthError(msg);
    throw new Error(`shopify store execute: ${msg}`);
  }
  if (parsed.errors?.length) throw new Error(`GraphQL: ${JSON.stringify(parsed.errors)}`);
  return parsed.data;
}

/** The CLI prints one JSON document, or JSON lines (events + a result). */
function parseCliOutput(text) {
  const t = text.trim();
  if (!t) return null;
  try {
    return JSON.parse(t);
  } catch {
    // fall through to JSON lines
  }
  const lines = t.split('\n').reverse();
  for (const line of lines) {
    try {
      const j = JSON.parse(line);
      if (j && ('data' in j || 'error' in j)) return j;
    } catch {
      // not JSON
    }
  }
  return null;
}

const PROFILES_QUERY = `query ShippingTiersProfiles {
  shop { currencyCode }
  deliveryProfiles(first: 10) {
    nodes {
      id
      name
      default
      profileItems(first: 25) { nodes { product { id title } } }
    }
  }
}`;

const PROFILE_QUERY = `query ShippingTiersProfile($id: ID!) {
  deliveryProfile(id: $id) {
    id
    name
    profileLocationGroups {
      locationGroup { id }
      locationGroupZones(first: 20) {
        nodes {
          zone { id name countries { code { countryCode restOfWorld } } }
          methodDefinitions(first: 30) {
            nodes {
              id
              name
              active
              rateProvider {
                ... on DeliveryRateDefinition { id price { amount currencyCode } }
                ... on DeliveryParticipant { id }
              }
              methodConditions {
                field
                operator
                conditionCriteria {
                  __typename
                  ... on Weight { unit value }
                  ... on MoneyV2 { amount currencyCode }
                }
              }
            }
          }
        }
      }
    }
  }
}`;

const PRODUCT_VARIANTS_QUERY = `query ShippingTiersVariants($id: ID!) {
  product(id: $id) {
    id
    title
    variants(first: 100) {
      nodes {
        id
        title
        inventoryItem { id requiresShipping measurement { weight { unit value } } }
      }
    }
  }
}`;

const MARK_FREE_QUERY = `query ShippingTiersMarkFree {
  products(first: 5, query: "title:Mark-free*") {
    nodes {
      id
      title
      variants(first: 10) { nodes { id title inventoryItem { id requiresShipping } } }
    }
  }
}`;

const PROFILE_UPDATE = `mutation ShippingTiersProfileUpdate($id: ID!, $profile: DeliveryProfileInput!) {
  deliveryProfileUpdate(id: $id, profile: $profile) {
    profile { id }
    userErrors { field message }
  }
}`;

const VARIANTS_UPDATE = `mutation ShippingTiersVariantsUpdate($productId: ID!, $variants: [ProductVariantsBulkInput!]!) {
  productVariantsBulkUpdate(productId: $productId, variants: $variants) {
    productVariants { id }
    userErrors { field message }
  }
}`;

// ── Printful ────────────────────────────────────────────────────────────────

function secret(name) {
  return execFileSync(
    'gcloud',
    ['secrets', 'versions', 'access', 'latest', '--secret', name, '--project', `roavvy-${env}`],
    { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
  ).trim();
}

/**
 * The countries the store sells to (Shopify Markets), from the Storefront
 * API's `localization.availableCountries`, as getShippingQuote reads them.
 * Null when the Storefront token isn't readable.
 */
async function storefrontCountries() {
  let token;
  try {
    token = process.env.SHOPIFY_STOREFRONT_TOKEN?.trim() || secret('SHOPIFY_STOREFRONT_TOKEN');
  } catch {
    return null;
  }
  const headers = { 'Content-Type': 'application/json' };
  if (token.startsWith('shpat_')) headers['Shopify-Storefront-Private-Token'] = token;
  else headers['X-Shopify-Storefront-Access-Token'] = token;
  const res = await fetch(`https://${store}/api/2025-01/graphql.json`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ query: '{ localization { availableCountries { isoCode } } }' }),
  });
  if (!res.ok) return null;
  const j = await res.json().catch(() => null);
  const list = j?.data?.localization?.availableCountries;
  return Array.isArray(list) ? list.map((c) => c.isoCode) : null;
}

function printfulKey() {
  if (process.env.PRINTFUL_API_KEY) return process.env.PRINTFUL_API_KEY.trim();
  return secret('PRINTFUL_API_KEY');
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function printfulRate(key, country, quantity, currency) {
  const state = STATES[country];
  for (let attempt = 0; attempt < 4; attempt++) {
    const res = await fetch('https://api.printful.com/shipping/rates', {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        recipient: { country_code: country, ...(state ? { state_code: state } : {}) },
        items: [{ variant_id: QUOTE_VARIANT, quantity }],
        currency,
      }),
    });
    if (res.status === 429) {
      await sleep(5000 * (attempt + 1));
      continue;
    }
    const rate = parseStandardRate(await res.json().catch(() => null));
    if (!rate) throw new Error(`Printful: no STANDARD rate for ${quantity} to ${country} (HTTP ${res.status})`);
    if (rate.currency && rate.currency !== currency) {
      throw new Error(`Printful answered in ${rate.currency}, not ${currency}, for ${country}`);
    }
    return rate;
  }
  throw new Error(`Printful: rate-limited for ${country}`);
}

/** { rates: number[10], minDays, maxDays } for one country. */
async function printfulQuote(key, country, currency) {
  const rates = [];
  let minDays = null;
  let maxDays = null;
  for (let q = 1; q <= MAX_ITEMS; q++) {
    const r = await printfulRate(key, country, q, currency);
    rates.push(r.amount);
    if (q === 1) ({ minDays, maxDays } = r);
    await sleep(250);
  }
  return { rates, minDays, maxDays };
}

// ── Output ──────────────────────────────────────────────────────────────────

function table(rows) {
  const widths = rows[0].map((_, c) => Math.max(...rows.map((r) => String(r[c]).length)));
  const line = (r) => '| ' + r.map((v, c) => String(v).padEnd(widths[c])).join(' | ') + ' |';
  return [line(rows[0]), '|' + widths.map((w) => '-'.repeat(w + 2)).join('|') + '|', ...rows.slice(1).map(line)].join('\n');
}

function weightLabel(items) {
  if (items === 1) return `0–${ITEM_GRAMS} g`;
  if (items === MAX_ITEMS) return `>${ITEM_GRAMS * (MAX_ITEMS - 1)} g`;
  return `${ITEM_GRAMS * (items - 1) + 1}–${ITEM_GRAMS * items} g`;
}

// ── Main ────────────────────────────────────────────────────────────────────

async function main() {
  console.log(`Shipping tiers — ${env} (${store})${apply ? ' — APPLY' : ' — dry run, nothing is changed'}\n`);

  // 1. Shopify: profiles, the apparel profile's zones.
  let shop;
  try {
    shop = shopify(PROFILES_QUERY);
  } catch (e) {
    if (e instanceof ShopifyAuthError) {
      console.error(`Shopify CLI is not authenticated for ${store}: ${e.message}`);
      console.error(`Authenticate first:\n  shopify store auth -s ${store} --scopes ${SCOPES}`);
      process.exit(3);
    }
    throw e;
  }
  const currency = shop.shop.currencyCode;
  const profiles = shop.deliveryProfiles.nodes;
  const apparel = profiles.find((p) => p.name === APPAREL_PROFILE);
  if (!apparel) throw new Error(`No "${APPAREL_PROFILE}" delivery profile in ${store}`);

  console.log(`Shop currency: ${currency}`);
  console.log('Delivery profiles:');
  for (const p of profiles) {
    const items = p.profileItems.nodes.map((n) => n.product.title);
    console.log(`  - ${p.name}${p.default ? ' (default)' : ''}: ${items.length ? items.join(', ') : '(no products)'}`);
  }

  const apparelProfile = shopify(PROFILE_QUERY, { id: apparel.id }).deliveryProfile;
  const groups = apparelProfile.profileLocationGroups;
  const zones = groups.flatMap((g) =>
    g.locationGroupZones.nodes.map((z) => ({
      locationGroupId: g.locationGroup.id,
      zone: z.zone,
      countries: zoneCountries(z.zone),
      methods: z.methodDefinitions.nodes,
    })),
  );
  const zoneSet = new Set(zones.flatMap((z) => z.countries));
  if (zoneSet.size === 0) throw new Error(`"${APPAREL_PROFILE}" has no country zones`);
  // Sold = the store's Markets countries (or --countries) that the profile ships to.
  let source;
  let wanted;
  if (onlyCountries) {
    wanted = onlyCountries;
    source = '--countries';
  } else {
    wanted = await storefrontCountries();
    source = wanted ? 'Storefront localization (Markets)' : `all zones of "${APPAREL_PROFILE}" (Storefront token unavailable)`;
    wanted ??= [...zoneSet];
  }
  const sold = wanted.filter((c) => zoneSet.has(c)).sort();
  const missing = wanted.filter((c) => !zoneSet.has(c));
  if (sold.length === 0) throw new Error(`None of ${wanted.join(', ')} is in a "${APPAREL_PROFILE}" zone`);
  console.log(`\nSold countries, from ${source}: ${sold.join(', ')}`);
  if (missing.length) console.log(`  WARNING: sold but in no "${APPAREL_PROFILE}" zone (apparel can't ship there): ${missing.join(', ')}`);

  // The other profiles' current rate (e.g. the tee in "Printful: Tshirts").
  const others = [];
  for (const p of profiles) {
    if (p.id === apparel.id || p.profileItems.nodes.length === 0) continue;
    if (!p.profileItems.nodes.some((n) => isApparelTitle(n.product.title))) continue;
    const full = shopify(PROFILE_QUERY, { id: p.id }).deliveryProfile;
    const pz = full.profileLocationGroups.flatMap((g) =>
      g.locationGroupZones.nodes.map((z) => ({ countries: zoneCountries(z.zone), methods: z.methodDefinitions.nodes })),
    );
    others.push({ name: p.name, zones: pz });
  }

  // 2. Printful quotes per country, in the shop currency.
  const key = printfulKey();
  const quotes = {};
  for (const cc of sold) {
    process.stdout.write(`Printful ${cc}: 1..${MAX_ITEMS} items in ${currency}… `);
    quotes[cc] = await printfulQuote(key, cc, currency);
    console.log('ok');
  }

  // 3. Per zone: plan and table.
  const plan = [];
  for (const z of zones) {
    const zoneSold = z.countries.filter((cc) => quotes[cc]);
    if (zoneSold.length === 0) {
      console.log(`\nZone "${z.zone.name}" (${z.countries.length} countries): none sold — left unchanged.`);
      continue;
    }
    const merged = mergeZoneQuotes(Object.fromEntries(zoneSold.map((cc) => [cc, quotes[cc]])));
    const methods = buildMethodDefinitions(merged, currency);
    plan.push({ ...z, merged, newMethods: methods });

    const unsold = z.countries.filter((cc) => !quotes[cc]);
    console.log(`\nZone "${z.zone.name}" (sold: ${zoneSold.join(', ')}) → "${methods[0].name}"`);
    if (unsold.length) console.log(`  Also in this zone, not sold (get the same tiers): ${unsold.join(', ')}`);
    if (merged.mixed) {
      console.log('  NOTE: sold countries in this zone have different Printful rates; the highest is used.');
    }
    for (const cc of zoneSold) {
      for (const d of rateDips(quotes[cc].rates)) {
        console.log(`  NOTE: Printful ${cc} charges less for ${d.items} items (${d.amount.toFixed(2)}) than for ${d.items - 1} (${d.previous.toFixed(2)}).`);
      }
    }
    const header = ['Items', 'Weight', `Now: ${APPAREL_PROFILE}`, ...others.map((o) => `Now: ${o.name}`), 'Proposed'];
    for (const cc of zoneSold) header.push(`Printful ${cc}`);
    const rows = [header];
    for (let n = 1; n <= MAX_ITEMS; n++) {
      const grams = n * ITEM_GRAMS;
      const otherCols = others.map((o) => {
        const oz = o.zones.find((x) => x.countries.includes(zoneSold[0]));
        return oz ? formatRate(currentRateFor(oz.methods, grams)) : '—';
      });
      rows.push([
        n === MAX_ITEMS ? `${n}+` : n,
        weightLabel(n),
        formatRate(currentRateFor(z.methods, grams)),
        ...otherCols,
        `${currency} ${methods[n - 1].rateDefinition.price.amount}`,
        ...zoneSold.map((cc) => quotes[cc].rates[n - 1].toFixed(2)),
      ]);
    }
    console.log(table(rows));
    console.log(`  Current methods: ${z.methods.map((m) => `${m.name}${m.active ? '' : ' (inactive)'}`).join('; ') || '(none)'}`);
  }

  // 4. Products: apparel variants and the mark-free add-on.
  const apparelProducts = new Map();
  for (const p of profiles) {
    for (const { product } of p.profileItems.nodes) {
      if (!isApparelTitle(product.title)) continue;
      // A product can sit in several profiles (variants split between them).
      const seen = apparelProducts.get(product.id);
      apparelProducts.set(product.id, { ...product, profiles: [...(seen?.profiles ?? []), p.name] });
    }
  }
  const variantPlan = [];
  console.log('\nApparel products (every variant → "Roavvy apparel", 200 g):');
  for (const prod of apparelProducts.values()) {
    const full = shopify(PRODUCT_VARIANTS_QUERY, { id: prod.id }).product;
    const vs = full.variants.nodes;
    const wrong = vs.filter((v) => {
      const w = v.inventoryItem?.measurement?.weight;
      return !(w && Math.abs((w.unit === 'GRAMS' ? 1 : w.unit === 'KILOGRAMS' ? 1000 : NaN) * w.value - ITEM_GRAMS) < 0.5);
    });
    const noShip = vs.filter((v) => v.inventoryItem && v.inventoryItem.requiresShipping === false);
    console.log(
      `  - ${prod.title} [${prod.profiles.join(', ')}]: ${vs.length} variants, ${wrong.length} not at ${ITEM_GRAMS} g` +
        (noShip.length ? `, ${noShip.length} marked no-shipping (left as is)` : ''),
    );
    variantPlan.push({ productId: prod.id, title: prod.title, inApparel: prod.profiles.every((n) => n === APPAREL_PROFILE), variants: vs, wrong });
  }
  const skipped = profiles.flatMap((p) =>
    p.profileItems.nodes.filter((n) => !isApparelTitle(n.product.title)).map((n) => `${n.product.title} [${p.name}]`),
  );
  if (skipped.length) console.log(`  Not apparel (unchanged): ${skipped.join(', ')}`);

  const markFree = shopify(MARK_FREE_QUERY).products.nodes.filter((p) => isMarkFreeTitle(p.title));
  if (markFree.length === 0) {
    console.log('\nMark-free add-on: not in this store (nothing to do).');
  } else {
    for (const p of markFree) {
      const ship = p.variants.nodes.filter((v) => v.inventoryItem?.requiresShipping !== false);
      console.log(`\nMark-free add-on "${p.title}": ${ship.length} of ${p.variants.nodes.length} variants require shipping` +
        (ship.length ? ' → set to false' : ' (ok)'));
    }
  }

  if (!apply) {
    console.log('\nDry run only. Re-run with --apply (owner approval) to change the store.');
    return;
  }

  // ── Apply ────────────────────────────────────────────────────────────────
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const typed = (await rl.question(`\nThis CHANGES ${store}. Type the store domain to continue: `)).trim();
  rl.close();
  if (typed !== store) {
    console.log('Not confirmed; nothing changed.');
    return;
  }

  const check = (payload, what) => {
    const errs = payload?.userErrors ?? [];
    if (errs.length) throw new Error(`${what}: ${JSON.stringify(errs)}`);
    console.log(`  ok: ${what}`);
  };

  // 1. Every apparel variant into "Roavvy apparel".
  const toMove = variantPlan.filter((p) => !p.inApparel).flatMap((p) => p.variants.map((v) => v.id));
  for (let i = 0; i < toMove.length; i += 250) {
    const chunk = toMove.slice(i, i + 250);
    const r = shopify(PROFILE_UPDATE, { id: apparel.id, profile: { variantsToAssociate: chunk } }, { mutation: true });
    check(r.deliveryProfileUpdate, `moved ${chunk.length} variants into "${APPAREL_PROFILE}"`);
  }

  // 2. 200 g on every apparel variant.
  for (const p of variantPlan) {
    if (p.wrong.length === 0) continue;
    const variants = p.wrong.map((v) => ({
      id: v.id,
      inventoryItem: { measurement: { weight: { value: ITEM_GRAMS, unit: 'GRAMS' } } },
    }));
    const r = shopify(VARIANTS_UPDATE, { productId: p.productId, variants }, { mutation: true });
    check(r.productVariantsBulkUpdate, `${p.title}: ${variants.length} variants set to ${ITEM_GRAMS} g`);
  }

  // 3. The mark-free add-on ships nothing.
  for (const p of markFree) {
    const variants = p.variants.nodes
      .filter((v) => v.inventoryItem?.requiresShipping !== false)
      .map((v) => ({ id: v.id, inventoryItem: { requiresShipping: false } }));
    if (variants.length === 0) continue;
    const r = shopify(VARIANTS_UPDATE, { productId: p.id, variants }, { mutation: true });
    check(r.productVariantsBulkUpdate, `${p.title}: requiresShipping false`);
  }

  // 4. Replace the method definitions, one location group at a time.
  const byGroup = new Map();
  for (const z of plan) {
    if (!byGroup.has(z.locationGroupId)) byGroup.set(z.locationGroupId, []);
    byGroup.get(z.locationGroupId).push({
      zoneId: z.zone.id,
      oldMethodIds: z.methods.map((m) => m.id),
      methods: z.newMethods,
    });
  }
  for (const [locationGroupId, zs] of byGroup) {
    const profile = buildZoneReplacementInput({ locationGroupId, zones: zs });
    const r = shopify(PROFILE_UPDATE, { id: apparel.id, profile }, { mutation: true });
    check(r.deliveryProfileUpdate, `${zs.length} zone(s) now have ${MAX_ITEMS} weight tiers`);
  }

  console.log('\nApplied. Check a checkout with 1 tee, 2 tees, and tee + tank (do not pay).');
  const left = profiles.filter((p) => p.id !== apparel.id && !p.default && p.profileItems.nodes.every((n) => isApparelTitle(n.product.title)));
  if (left.length) console.log(`Now-empty profile(s) to delete in admin: ${left.map((p) => p.name).join(', ')}`);
}

main().catch((e) => {
  console.error(`\nFailed: ${e.message}`);
  process.exit(1);
});
