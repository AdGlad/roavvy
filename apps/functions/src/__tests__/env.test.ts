// M229 — per-environment dev guard.
//
// Outside prod, Printful orders are ALWAYS confirm=false drafts and the live
// Shopify store is refused. Prod needs project roavvy-prod AND ROAVVY_ENV=prod.

import {
  allowedShopifyStoreDomain,
  isProdEnvironment,
  printfulOrderUrl,
} from '../env';

const DRAFT = 'https://api.printful.com/orders?confirm=false';
const CONFIRMED = 'https://api.printful.com/orders';

const KEYS = [
  'GCLOUD_PROJECT',
  'GCP_PROJECT',
  'ROAVVY_ENV',
  'PRINTFUL_CONFIRM_ORDERS',
  'SHOPIFY_STORE_DOMAIN',
];
const saved: Record<string, string | undefined> = {};

function setEnv(vars: Record<string, string | undefined>) {
  for (const k of KEYS) delete process.env[k];
  for (const [k, v] of Object.entries(vars)) {
    if (v !== undefined) process.env[k] = v;
  }
}

beforeAll(() => {
  for (const k of KEYS) saved[k] = process.env[k];
});
afterAll(() => setEnv(saved));

describe('dev can never confirm a Printful order', () => {
  const devCases: Array<[string, Record<string, string | undefined>]> = [
    ['dev project, dev env', { GCLOUD_PROJECT: 'roavvy-dev', ROAVVY_ENV: 'dev' }],
    ['dev project claiming prod env', { GCLOUD_PROJECT: 'roavvy-dev', ROAVVY_ENV: 'prod' }],
    ['prod project, ROAVVY_ENV missing', { GCLOUD_PROJECT: 'roavvy-prod' }],
    ['prod project, ROAVVY_ENV=dev', { GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'dev' }],
    ['no project at all', { ROAVVY_ENV: 'prod' }],
    ['unknown project', { GCLOUD_PROJECT: 'someone-else', ROAVVY_ENV: 'prod' }],
  ];

  test.each(devCases)('%s → draft, even with PRINTFUL_CONFIRM_ORDERS=true', (_, vars) => {
    setEnv({ ...vars, PRINTFUL_CONFIRM_ORDERS: 'true' });
    expect(isProdEnvironment()).toBe(false);
    expect(printfulOrderUrl(false)).toBe(DRAFT);
    expect(printfulOrderUrl(true)).toBe(DRAFT);
  });
});

describe('prod', () => {
  const prod = { GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'prod' };

  test('real order with confirm on → confirmed', () => {
    setEnv({ ...prod, PRINTFUL_CONFIRM_ORDERS: 'true' });
    expect(isProdEnvironment()).toBe(true);
    expect(printfulOrderUrl(false)).toBe(CONFIRMED);
  });

  test('Shopify test order → draft', () => {
    setEnv({ ...prod, PRINTFUL_CONFIRM_ORDERS: 'true' });
    expect(printfulOrderUrl(true)).toBe(DRAFT);
  });

  test('confirm off or unset → draft', () => {
    setEnv({ ...prod, PRINTFUL_CONFIRM_ORDERS: 'false' });
    expect(printfulOrderUrl(false)).toBe(DRAFT);
    setEnv(prod);
    expect(printfulOrderUrl(false)).toBe(DRAFT);
  });
});

describe('Shopify store domain', () => {
  test('dev refuses the live store', () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-dev', ROAVVY_ENV: 'dev', SHOPIFY_STORE_DOMAIN: 'Roavvy.myshopify.com' });
    expect(allowedShopifyStoreDomain()).toBeNull();
  });

  test("dev refuses the live store's myshopify domain", () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-dev', ROAVVY_ENV: 'dev', SHOPIFY_STORE_DOMAIN: 'z8utts-zq.myshopify.com' });
    expect(allowedShopifyStoreDomain()).toBeNull();
  });

  test('prod allows the live myshopify domain', () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'prod', SHOPIFY_STORE_DOMAIN: 'z8utts-zq.myshopify.com' });
    expect(allowedShopifyStoreDomain()).toBe('z8utts-zq.myshopify.com');
  });

  test('dev allows a dev store', () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-dev', ROAVVY_ENV: 'dev', SHOPIFY_STORE_DOMAIN: 'roavvy-dev.myshopify.com' });
    expect(allowedShopifyStoreDomain()).toBe('roavvy-dev.myshopify.com');
  });

  test('prod allows the live store', () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'prod', SHOPIFY_STORE_DOMAIN: 'roavvy.myshopify.com' });
    expect(allowedShopifyStoreDomain()).toBe('roavvy.myshopify.com');
  });

  test('unset → null', () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'prod' });
    expect(allowedShopifyStoreDomain()).toBeNull();
  });
});
