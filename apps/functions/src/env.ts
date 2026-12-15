import {
  defineBoolean,
  defineSecret,
  defineString,
  projectID,
} from 'firebase-functions/params';

/**
 * Per-environment backend configuration (M229, ADR-187).
 *
 * Secrets live in Secret Manager in each Firebase project
 * (`firebase functions:secrets:set NAME --project roavvy-dev|roavvy-prod`,
 * see scripts/secrets/set-secrets.sh) and are bound to the functions that use
 * them through `secrets: [...]`. Non-secret params come from the committed
 * `.env.roavvy-dev` / `.env.roavvy-prod` files.
 *
 * Every `.value()` call reads `process.env`, so tests set plain env vars.
 * Local emulator runs read secrets from the gitignored `.secret.local`.
 */

// ── Secrets (Secret Manager, one value per project) ─────────────────────────
export const shopifyStorefrontToken = defineSecret('SHOPIFY_STOREFRONT_TOKEN');
export const shopifyClientSecret = defineSecret('SHOPIFY_CLIENT_SECRET');
export const printfulApiKey = defineSecret('PRINTFUL_API_KEY');
/** M273: the token in the Printful order-webhook URL (`?t=`). */
export const printfulWebhookToken = defineSecret('PRINTFUL_WEBHOOK_TOKEN');

/** Secrets used by the cart / price callables. */
export const STOREFRONT_SECRETS = [shopifyStorefrontToken];

// ── Non-secret params (.env.<projectId>) ────────────────────────────────────
export const shopifyStoreDomain = defineString('SHOPIFY_STORE_DOMAIN', {
  default: '',
  description: 'Shopify store domain for this environment (dev store on roavvy-dev).',
});

/** M273: this environment's Shopify app client id (Admin API, client credentials). */
export const shopifyClientId = defineString('SHOPIFY_CLIENT_ID', {
  default: '',
  description: "The Dev Dashboard app's client id (Roavvy Dev / Roavvy Firebase).",
});

export const roavvyEnv = defineString('ROAVVY_ENV', {
  default: 'dev',
  description: "'prod' only on roavvy-prod. Anything else is treated as dev.",
});

export const printfulConfirmOrders = defineBoolean('PRINTFUL_CONFIRM_ORDERS', {
  default: false,
  description: 'Send real Printful orders straight to production. Prod only; dev is always draft.',
});

/**
 * M219 (ADR-186 decision 4): create Printful orders with the v2 Orders API
 * (`POST /v2/orders`, draft → confirmation). Off by default: v1 is the
 * default and the fallback. Turned on per project in `.env.<projectId>`.
 */
export const printfulOrdersV2 = defineBoolean('PRINTFUL_ORDERS_V2', {
  default: false,
  description: 'Create Printful orders with the v2 Orders API (v1 when off).',
});

export const roavvyLogoUrl = defineString('ROAVVY_LOGO_URL', {
  default: '',
  description: 'Logo URL for the Printful packing slip.',
});

// ── Environment detection ───────────────────────────────────────────────────
export const PROD_PROJECT_ID = 'roavvy-prod';

/**
 * The live store's domains: its primary domain and its real `.myshopify.com`
 * domain. Dev functions must never talk to either.
 */
export const PROD_SHOPIFY_DOMAINS: readonly string[] = [
  'roavvy.myshopify.com',
  'z8utts-zq.myshopify.com',
];

function currentProjectId(): string {
  try {
    const id = projectID.value();
    if (id) return id;
  } catch {
    // Fall through to the raw env vars.
  }
  return process.env['GCLOUD_PROJECT'] ?? process.env['GCP_PROJECT'] ?? '';
}

/**
 * Fails closed: this is prod only when BOTH the project is roavvy-prod AND
 * ROAVVY_ENV is 'prod'. A missing or wrong param means dev.
 */
export function isProdEnvironment(): boolean {
  return currentProjectId() === PROD_PROJECT_ID && roavvyEnv.value() === 'prod';
}

/**
 * Whether a Printful order is confirmed (dev guard, M229).
 *
 * Confirmed orders (which print and ship) only happen in prod, for real
 * Shopify orders, with PRINTFUL_CONFIRM_ORDERS on. Everything else stays a
 * draft. The same rule for v1 and v2 orders (M219).
 */
export function printfulShouldConfirm(isTestOrder: boolean): boolean {
  return isProdEnvironment() && printfulConfirmOrders.value() && !isTestOrder;
}

/**
 * Which Printful Orders API creates orders (M219). v1 unless
 * PRINTFUL_ORDERS_V2 is on; a missing or unreadable param means v1.
 */
export function printfulOrdersApi(): 'v1' | 'v2' {
  try {
    return printfulOrdersV2.value() ? 'v2' : 'v1';
  } catch {
    return 'v1';
  }
}

/** The Printful v1 order URL: `confirm=false` unless printfulShouldConfirm. */
export function printfulOrderUrl(isTestOrder: boolean): string {
  const confirm = printfulShouldConfirm(isTestOrder);
  return confirm
    ? 'https://api.printful.com/orders'
    : 'https://api.printful.com/orders?confirm=false';
}

/**
 * The Shopify store domain, or null when this environment may not use it.
 * Outside prod, the live store domain is refused.
 */
export function allowedShopifyStoreDomain(): string | null {
  const domain = shopifyStoreDomain.value().trim();
  if (!domain) return null;
  if (!isProdEnvironment() && PROD_SHOPIFY_DOMAINS.includes(domain.toLowerCase())) {
    console.error('[env] refusing the live Shopify store outside prod');
    return null;
  }
  return domain;
}
