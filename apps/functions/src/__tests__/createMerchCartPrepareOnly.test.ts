// M274 — createMerchCart({prepareOnly}) makes no Shopify cart; without the
// flag it behaves exactly as before (1.1.x apps). Runs the real onCall handler
// with Firestore, Storage, Shopify and Printful replaced by fakes.

const mockWrites: Array<{ path: string; op: 'set' | 'update'; data: Record<string, unknown> }> = [];

function mockRef(path: string): Record<string, unknown> {
  const id = path.split('/').pop() as string;
  return {
    id,
    path,
    set: jest.fn(async (data: Record<string, unknown>) => {
      mockWrites.push({ path, op: 'set', data });
    }),
    update: jest.fn(async (data: Record<string, unknown>) => {
      mockWrites.push({ path, op: 'update', data });
    }),
    get: jest.fn(async () => ({ exists: false, data: () => undefined })),
    collection: (name: string) => mockCollection(`${path}/${name}`),
  };
}
function mockCollection(path: string) {
  return { doc: (id?: string) => mockRef(`${path}/${id ?? 'auto-id'}`) };
}

jest.mock('firebase-admin/app', () => ({ initializeApp: jest.fn() }));
jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => ({ collection: (n: string) => mockCollection(n) })),
  Timestamp: {
    now: jest.fn(() => 'NOW'),
    fromDate: jest.fn(() => 'EXPIRES'),
    fromMillis: jest.fn((ms: number) => ms),
  },
}));
jest.mock('firebase-admin/storage', () => ({
  getStorage: jest.fn(() => ({
    bucket: jest.fn(() => ({
      file: jest.fn((p: string) => ({
        save: jest.fn().mockResolvedValue(undefined),
        getSignedUrl: jest.fn().mockResolvedValue([`https://signed.example/${p}`]),
      })),
    })),
  })),
}));
jest.mock('firebase-functions/v2/https', () => ({
  onCall: jest.fn((opts: unknown, fn: Function) => fn),
  onRequest: jest.fn((opts: unknown, fn: Function) => fn),
  HttpsError: class HttpsError extends Error {
    constructor(public code: string, message: string) {
      super(message);
    }
  },
}));
jest.mock('flag-icons/package.json', () => ({ name: 'flag-icons', version: '0.0.0-mock' }), { virtual: true });
jest.mock('../imageGen', () => ({ generateFlagGrid: jest.fn() }));
jest.mock('dotenv', () => ({ config: jest.fn() }));
jest.mock('../dailyChallenge', () => ({ scheduleDailyChallenge: jest.fn(), getDailyChallenge: jest.fn() }));
jest.mock('../commerceGate', () => ({
  assertCommerceEnabled: jest.fn(),
  assertCommerceAllowed: jest.fn().mockResolvedValue(undefined),
}));
jest.mock('../shippingQuote', () => ({
  shippingQuote: jest.fn().mockResolvedValue({ sold: true }),
  shippabilityError: jest.fn(() => null),
}));
jest.mock('../catalogue', () => ({
  canonicalVariantGid: (g: string) => g,
  storeVariantGid: (g: string) => g,
  markFreeVariantGid: () => 'gid://shopify/ProductVariant/ADDON',
  priceVariantGids: () => ({ tshirt: null, poster: null, tank: null, rib: null }),
}));
jest.mock('../env', () => {
  const actual = jest.requireActual('../env');
  return {
    ...actual,
    allowedShopifyStoreDomain: () => 'test-shop.myshopify.com',
    shopifyStorefrontToken: { value: () => 'public-token' },
    printfulApiKey: { value: () => 'printful-key' },
    roavvyLogoUrl: { value: () => '' },
  };
});

// M297: a controlled variants map (the cache in index.ts keeps this object;
// tests change its garments). Empty = no priced variant: the app's variant
// is used, as before M297.
const mockVariantMap: { garments: Record<string, unknown> } = { garments: {} };
jest.mock('../pricedVariant', () => {
  const actual = jest.requireActual('../pricedVariant');
  return { ...actual, loadVariantMap: () => mockVariantMap };
});

const mockFetch = jest.fn();
global.fetch = mockFetch as unknown as typeof fetch;

import { PRINT_DIMENSIONS, PRINTFUL_VARIANT_IDS } from '../printDimensions';
import { CART_CREATE_MUTATION, createMerchCart } from '../index';

// A tee variant with print dimensions and a Printful variant.
const VARIANT = Object.keys(PRINT_DIMENSIONS).find(
  (g) => (PRINTFUL_VARIANT_IDS as Record<string, number>)[g] && !g.includes('tank') && !g.includes('rib'),
) as string;

type Req = { url: string; body: Record<string, unknown> };
let requests: Req[] = [];

function stubNetwork() {
  requests = [];
  mockFetch.mockImplementation(async (url: string, init: { body?: string }) => {
    const body = init?.body ? JSON.parse(init.body) : {};
    requests.push({ url, body });
    if (url.includes('myshopify.com')) {
      if (String(body.query).includes('cartCreate')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            data: {
              cartCreate: {
                cart: {
                  id: 'gid://shopify/Cart/legacy',
                  checkoutUrl: 'https://shop.example/checkout/legacy',
                  cost: { totalAmount: { amount: '44.95', currencyCode: 'AUD' } },
                },
                userErrors: [],
              },
            },
          }),
        };
      }
      return {
        ok: true,
        status: 200,
        json: async () => ({
          data: {
            nodes: [
              { id: VARIANT, price: { amount: '39.95', currencyCode: 'AUD' } },
              { id: 'gid://shopify/ProductVariant/ADDON', price: { amount: '5.0', currencyCode: 'AUD' } },
            ],
          },
        }),
      };
    }
    // Printful mockup task.
    return { ok: true, status: 200, text: async () => JSON.stringify({ data: [{ id: 777 }] }) };
  });
}

const request = (extra: Record<string, unknown> = {}) => ({
  auth: { uid: 'buyer-1' },
  rawRequest: { ip: '203.0.113.9' },
  data: {
    variantId: VARIANT,
    buyerCountry: 'au',
    selectedCountryCodes: ['AU', 'JP'],
    quantity: 1,
    frontPrintStoragePath: 'front_print_files/cfg-1.png',
    clientConfigId: 'cfg-1',
    markFree: true,
    ...extra,
  },
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const call = (req: unknown) => (createMerchCart as any)(req);

beforeEach(() => {
  mockWrites.length = 0;
  mockVariantMap.garments = {};
  stubNetwork();
});

describe('createMerchCart without prepareOnly (1.1.x apps)', () => {
  it('creates the Shopify cart, then the mockup, and returns the checkout — as before', async () => {
    expect(VARIANT).toBeDefined();
    const res = await call(request());

    expect(res).toEqual({
      checkoutUrl: 'https://shop.example/checkout/legacy',
      cartId: 'gid://shopify/Cart/legacy',
      merchConfigId: 'cfg-1',
      totalPrice: { amount: '44.95', currencyCode: 'AUD' },
      frontMockupUrl: null,
      backMockupUrl: null,
    });

    expect(requests.map((r) => (r.url.includes('myshopify') ? 'shopify' : r.url))).toEqual([
      'shopify',
      'https://api.printful.com/v2/mockup-tasks',
    ]);
    expect(requests[0].body).toEqual({
      query: CART_CREATE_MUTATION,
      variables: {
        lines: [
          { merchandiseId: VARIANT, quantity: 1 },
          { merchandiseId: 'gid://shopify/ProductVariant/ADDON', quantity: 1 },
        ],
        attributes: [{ key: 'merchConfigId', value: 'cfg-1' }],
        country: 'AU',
      },
    });

    const configPath = 'users/buyer-1/merch_configs/cfg-1';
    const ops = mockWrites.filter((w) => w.path === configPath);
    expect(ops[0]).toMatchObject({ op: 'set', data: { configId: 'cfg-1', status: 'pending', markFree: true } });
    expect(ops.map((o) => o.data)).toContainEqual({ shopifyCartId: 'gid://shopify/Cart/legacy', status: 'cart_created' });
    expect(ops[ops.length - 1].data).toEqual({ mockupStatus: 'generating', printfulMockupTaskId: 777, updatedAt: 'NOW' });
  });

  it('prepareOnly: false is the same as no flag', async () => {
    const res = await call(request({ prepareOnly: false }));
    expect(res.checkoutUrl).toBe('https://shop.example/checkout/legacy');
    expect(requests.some((r) => String(r.body.query).includes('cartCreate'))).toBe(true);
  });
});

describe('createMerchCart with prepareOnly (M274)', () => {
  it('writes the config and starts the mockup, but creates no Shopify cart', async () => {
    const res = await call(request({ prepareOnly: true, quantity: 2 }));

    expect(res).toEqual({
      merchConfigId: 'cfg-1',
      checkoutUrl: null,
      cartId: null,
      // (39.95 + 5.00 add-on) × 2, from Shopify's prices.
      totalPrice: { amount: '89.90', currencyCode: 'AUD' },
      frontMockupUrl: null,
      backMockupUrl: null,
    });
    expect(requests.some((r) => String(r.body.query).includes('cartCreate'))).toBe(false);
    expect(requests.some((r) => r.url === 'https://api.printful.com/v2/mockup-tasks')).toBe(true);

    const configOps = mockWrites.filter((w) => w.path === 'users/buyer-1/merch_configs/cfg-1').map((w) => w.data);
    expect(configOps[0]).toMatchObject({ configId: 'cfg-1', quantity: 2, status: 'pending' });
    expect(configOps).toContainEqual(expect.objectContaining({ designStatus: 'files_ready' }));
    expect(configOps).toContainEqual({ mockupStatus: 'generating', printfulMockupTaskId: 777, updatedAt: 'NOW' });
    expect(configOps.some((d) => d.status === 'cart_created')).toBe(false);
  });

  it('a price Shopify cannot give is null, never a failure', async () => {
    mockFetch.mockImplementation(async (url: string, init: { body?: string }) => {
      requests.push({ url, body: init?.body ? JSON.parse(init.body) : {} });
      if (url.includes('myshopify.com')) return { ok: false, status: 503, json: async () => ({}) };
      return { ok: true, status: 200, text: async () => JSON.stringify({ data: [{ id: 778 }] }) };
    });
    const res = await call(request({ prepareOnly: true }));
    expect(res.totalPrice).toBeNull();
    expect(res.checkoutUrl).toBeNull();
  });
});

// ── M297: the priced variant, from the stored print files ────────────────────

describe('createMerchCart charges for what the design prints (M297)', () => {
  const ONE = 'gid://shopify/ProductVariant/ONE-SIDE';
  const BOTH = 'gid://shopify/ProductVariant/FRONT-AND-BACK';

  beforeEach(() => {
    // VARIANT is a prod tee GID (Black / S).
    mockVariantMap.garments = { tee: { Black: { S: { one: ONE, both: BOTH } } } };
    mockFetch.mockImplementation(async (url: string, init: { body?: string }) => {
      const body = init?.body ? JSON.parse(init.body) : {};
      requests.push({ url, body });
      if (url.includes('myshopify.com')) {
        if (String(body.query).includes('cartCreate')) {
          return {
            ok: true,
            status: 200,
            json: async () => ({
              data: { cartCreate: { cart: { id: 'c', checkoutUrl: 'https://co', cost: { totalAmount: { amount: '1', currencyCode: 'AUD' } } }, userErrors: [] } },
            }),
          };
        }
        return {
          ok: true,
          status: 200,
          json: async () => ({
            data: {
              nodes: [
                { id: ONE, price: { amount: '39.99', currencyCode: 'AUD' } },
                { id: BOTH, price: { amount: '49.99', currencyCode: 'AUD' } },
                { id: VARIANT, price: { amount: '29.99', currencyCode: 'AUD' } },
                { id: 'gid://shopify/ProductVariant/ADDON', price: { amount: '5.00', currencyCode: 'AUD' } },
              ],
            },
          }),
        };
      }
      return { ok: true, status: 200, text: async () => JSON.stringify({ data: [{ id: 777 }] }) };
    });
  });

  const cartLines = () => requests.find((r) => String(r.body.query).includes('cartCreate'))!.body.variables as {
    lines: Array<{ merchandiseId: string; quantity: number }>;
  };

  it('legacy (1.1.x): a front-only design goes in the cart as the One side variant', async () => {
    await call(request({ markFree: false }));
    expect(cartLines().lines).toEqual([{ merchandiseId: ONE, quantity: 1 }]);
  });

  it('legacy: front and back print files → the Front & back variant, with the add-on', async () => {
    await call(request({ backPrintStoragePath: 'back_print_files/cfg-1.png' }));
    expect(cartLines().lines).toEqual([
      { merchandiseId: BOTH, quantity: 1 },
      { merchandiseId: 'gid://shopify/ProductVariant/ADDON', quantity: 1 },
    ]);
  });

  it('a label file never counts as a side', async () => {
    await call(request({ markFree: false, labelOutsideStoragePath: 'label_files/cfg-1.png' }));
    expect(cartLines().lines).toEqual([{ merchandiseId: ONE, quantity: 1 }]);
  });

  it('prepareOnly: the total is the priced variant × quantity, plus mark-free', async () => {
    const one = await call(request({ prepareOnly: true, quantity: 2, markFree: false }));
    expect(one.totalPrice).toEqual({ amount: '79.98', currencyCode: 'AUD' });
    const both = await call(request({ prepareOnly: true, quantity: 1, backPrintStoragePath: 'back_print_files/cfg-1.png' }));
    expect(both.totalPrice).toEqual({ amount: '54.99', currencyCode: 'AUD' });
  });

  it('a combination the map lacks falls back to the app\'s variant (as before)', async () => {
    mockVariantMap.garments = { tee: {} };
    await call(request({ markFree: false }));
    expect(cartLines().lines).toEqual([{ merchandiseId: VARIANT, quantity: 1 }]);
  });
});
