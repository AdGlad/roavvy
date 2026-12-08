import { isProdEnvironment } from './env';
import {
  RIB_STORE_GIDS,
  TANK_STORE_GIDS,
  isRibKey,
  isTankKey,
  ribKey,
  tankKey,
} from './garments';
import devGidMap from './assets/shopify/prod_to_dev_gids.json';

/**
 * Per-environment Shopify catalogue (M229).
 *
 * The functions' own tables (PRINT_DIMENSIONS, PRINTFUL_VARIANT_IDS) are keyed
 * by the PROD Shopify variant GIDs. The roavvy-dev development store has its
 * own copy of the tee product with different GIDs
 * (infra/shopify/roavvy-dev/prod_to_dev_gids.json, mirrored into
 * src/assets/shopify/). The poster product was NOT copied: posters are
 * prod-only.
 *
 * Until the app picks GIDs per environment (follow-up after M228/#185), a dev
 * build may still send prod GIDs, so dev accepts both forms.
 */

const PROD_TO_DEV: Record<string, string> = devGidMap.variants;
const DEV_TO_PROD: Record<string, string> = Object.fromEntries(
  Object.entries(PROD_TO_DEV).map(([prod, dev]) => [dev, prod]),
);

/** Prod GID of the tee variant used for the "from" price. */
export const PROD_TSHIRT_PRICE_VARIANT_GID = 'gid://shopify/ProductVariant/47577103466683';
/** Prod GID of the poster variant used for the "from" price (prod only). */
export const PROD_POSTER_PRICE_VARIANT_GID = 'gid://shopify/ProductVariant/47577104318651';

/**
 * Mark-free upgrade (M234): the add-on line charged when a traveller removes
 * the Roavvy mark from a tee. A separate, non-shipping Shopify product so the
 * checkout shows and charges it; it is never sent to Printful (orders are
 * built from the MerchConfig, not from Shopify line items).
 *
 * DEV: "Mark-free upgrade" on roavvy-dev.myshopify.com, $5.00, created
 * 2026-12-02 (infra/shopify/roavvy-dev/README.md).
 */
export const DEV_MARK_FREE_VARIANT_GID = 'gid://shopify/ProductVariant/48056037834841';

/**
 * PROD — CONFIG GAP: the add-on product does not exist in
 * roavvy.myshopify.com yet. Until it is created (same title, $5.00, no
 * shipping, published to the storefront) and its variant GID set here, prod
 * refuses `markFree` with failed-precondition and getMerchPrices reports no
 * add-on price, so the app keeps the mark on and hides the paid option.
 */
export const PROD_MARK_FREE_VARIANT_GID: string | null = null;

/** The mark-free add-on's variant GID in THIS environment's store, or null. */
export function markFreeVariantGid(): string | null {
  return isProdEnvironment() ? PROD_MARK_FREE_VARIANT_GID : DEV_MARK_FREE_VARIANT_GID;
}

/**
 * The prod-keyed GID for internal lookups (print dimensions, Printful
 * variant). Dev GIDs are mapped back; anything else passes through.
 */
/** A tank's store GID (either store) → its stable id (M252). */
const TANK_BY_STORE_GID: Record<string, string> = Object.fromEntries([
  ...Object.entries(TANK_STORE_GIDS.dev),
  ...Object.entries(TANK_STORE_GIDS.prod),
  // M253: the micro-rib tank, the same way.
  ...Object.entries(RIB_STORE_GIDS.dev),
  ...Object.entries(RIB_STORE_GIDS.prod),
].map(([key, gid]) => [gid, key]));

export function canonicalVariantGid(gid: string): string {
  return DEV_TO_PROD[gid] ?? TANK_BY_STORE_GID[gid] ?? gid;
}

/**
 * The GID to send to THIS environment's Shopify store, or null when the
 * variant does not exist there (e.g. a poster on dev).
 */
export function storeVariantGid(gid: string): string | null {
  const prodGid = canonicalVariantGid(gid);
  if (isTankKey(prodGid) || isRibKey(prodGid)) {
    const stores = isTankKey(prodGid) ? TANK_STORE_GIDS : RIB_STORE_GIDS;
    const table = isProdEnvironment() ? stores.prod : stores.dev;
    return table[prodGid] ?? null;
  }
  if (isProdEnvironment()) return prodGid;
  return PROD_TO_DEV[prodGid] ?? null;
}

/** Storefront GIDs to query for the "from" prices in this environment. */
export function priceVariantGids(): {
  tshirt: string | null;
  poster: string | null;
  tank: string | null;
  rib: string | null;
} {
  return {
    tshirt: storeVariantGid(PROD_TSHIRT_PRICE_VARIANT_GID),
    poster: storeVariantGid(PROD_POSTER_PRICE_VARIANT_GID),
    // M252: null in a store without the tank (prod until it is added), so
    // the app doesn't offer it.
    tank: storeVariantGid(tankKey('Black', 'M')),
    // M253: the micro-rib tank.
    rib: storeVariantGid(ribKey('Black', 'M')),
  };
}
