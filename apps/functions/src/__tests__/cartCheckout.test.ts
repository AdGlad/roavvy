// M274 — one Shopify checkout for many designs (createCartCheckout).

import {
  CartCheckoutDeps,
  CheckoutConfig,
  CheckoutError,
  buildCheckoutLines,
  cartShippabilityError,
  notReadyReason,
  parseCartCreateResponse,
  parseDiscountCode,
  parseCheckoutItems,
  preparedTotal,
  runCartCheckout,
} from '../cartCheckout';
import type { Garment } from '../garments';
import type { ShippingQuote } from '../shippingQuote';

const UID = 'buyer-1';
const ADDON = 'gid://shopify/ProductVariant/999';

function config(id: string, over: Partial<CheckoutConfig> = {}): CheckoutConfig {
  return {
    configId: id,
    userId: UID,
    variantId: `gid://shopify/ProductVariant/${id}`,
    status: 'pending',
    designStatus: 'files_ready',
    frontPrintFileStoragePath: `front_print_files/${id}.png`,
    backPrintFileStoragePath: null,
    frontMockupUrl: `https://mockups.example/${id}.png`,
    markFree: false,
    ...over,
  };
}

function quote(over: Partial<ShippingQuote> = {}, ships: Partial<Record<Garment, boolean>> = {}): ShippingQuote {
  const g = (s: boolean) => ({ ships: s, rate: '1', currency: 'AUD', minDays: 1, maxDays: 2 });
  return {
    country: 'AU',
    sold: true,
    currency: 'AUD',
    dutiesMayApply: false,
    garments: { tee: g(ships.tee ?? true), tank: g(ships.tank ?? true), rib: g(ships.rib ?? true) },
    soldCountries: ['AU'],
    ...over,
  };
}

function fakeDeps(configs: Record<string, CheckoutConfig | null>, over: Partial<CartCheckoutDeps> = {}) {
  const sessions: Array<{ uid: string; id: string; doc: Record<string, unknown> }> = [];
  const configUpdates: Array<{ configId: string; fields: Record<string, unknown> }> = [];
  const carts: Array<Parameters<CartCheckoutDeps['createCart']>[0]> = [];
  const deps: CartCheckoutDeps = {
    loadConfig: async (_uid, id) => configs[id] ?? null,
    quote: async () => quote(),
    garmentOf: (v) => (v.endsWith('tank') ? 'tank' : 'tee'),
    storeVariantGid: (v) => v,
    markFreeGid: ADDON,
    createCart: async (variables) => {
      carts.push(variables);
      return {
        id: 'gid://shopify/Cart/c1',
        checkoutUrl: 'https://shop.example/checkout/c1',
        cost: { subtotalAmount: { amount: '120.0', currencyCode: 'AUD' } },
      };
    },
    newSessionId: () => 'session-1',
    writeSession: async (uid, id, doc) => {
      sessions.push({ uid, id, doc });
    },
    updateConfig: async (_uid, configId, fields) => {
      configUpdates.push({ configId, fields });
    },
    now: () => 'NOW',
    log: () => undefined,
    ...over,
  };
  return { deps, sessions, configUpdates, carts };
}

async function code(p: Promise<unknown> | (() => unknown)): Promise<string | undefined> {
  try {
    if (typeof p === 'function') p();
    else await p;
  } catch (e) {
    return (e as CheckoutError).code;
  }
  return undefined;
}

describe('parseCheckoutItems', () => {
  it('accepts 1 to 10 unique items with quantity 1 to 5', () => {
    expect(parseCheckoutItems([{ configId: 'a', quantity: 1 }, { configId: 'b', quantity: 5 }])).toEqual([
      { configId: 'a', quantity: 1 },
      { configId: 'b', quantity: 5 },
    ]);
    const ten = Array.from({ length: 10 }, (_, i) => ({ configId: `c${i}`, quantity: 5 }));
    expect(parseCheckoutItems(ten)).toHaveLength(10);
  });

  it.each([
    ['no list', undefined],
    ['an empty list', []],
    ['more than 10 items', Array.from({ length: 11 }, (_, i) => ({ configId: `c${i}`, quantity: 1 }))],
    ['a quantity over 5', [{ configId: 'a', quantity: 6 }]],
    ['a quantity of 0', [{ configId: 'a', quantity: 0 }]],
    ['a fractional quantity', [{ configId: 'a', quantity: 1.5 }]],
    ['a missing configId', [{ quantity: 1 }]],
    ['a configId with a slash', [{ configId: 'a/b', quantity: 1 }]],
    ['duplicates', [{ configId: 'a', quantity: 1 }, { configId: 'a', quantity: 2 }]],
  ])('refuses %s with invalid-argument', async (_name, raw) => {
    expect(await code(() => parseCheckoutItems(raw))).toBe('invalid-argument');
  });
});

describe('notReadyReason', () => {
  it('a prepared design with its mockup is ready', () => {
    expect(notReadyReason(config('a'), UID)).toBeNull();
  });

  it.each<[string, CheckoutConfig | null, string]>([
    ['missing', null, 'missing'],
    ["someone else's config", config('a', { userId: 'other' }), 'not_owner'],
    ['an ordered config', config('a', { status: 'ordered' }), 'ordered'],
    ['no variant', config('a', { variantId: null }), 'no_variant'],
    ['no print file', config('a', { frontPrintFileStoragePath: null }), 'no_print_files'],
    ['a failed generation', config('a', { designStatus: 'generation_error' }), 'no_print_files'],
    ['no mockup yet', config('a', { frontMockupUrl: null }), 'no_mockup'],
  ])('%s is not ready', (_name, c, reason) => {
    expect(notReadyReason(c, UID)).toBe(reason);
  });
});

describe('buildCheckoutLines', () => {
  it('3 designs, one mark-free, give 4 lines with the right quantities and attributes', () => {
    const lines = buildCheckoutLines(
      [
        { configId: 'a', variantGid: 'gid://v/1', quantity: 2, markFree: false },
        { configId: 'b', variantGid: 'gid://v/2', quantity: 1, markFree: true },
        { configId: 'c', variantGid: 'gid://v/3', quantity: 3, markFree: undefined },
      ],
      ADDON,
    );
    expect(lines).toEqual([
      { merchandiseId: 'gid://v/1', quantity: 2, attributes: [{ key: '_merchConfigId', value: 'a' }] },
      { merchandiseId: 'gid://v/2', quantity: 1, attributes: [{ key: '_merchConfigId', value: 'b' }] },
      { merchandiseId: ADDON, quantity: 1, attributes: [{ key: '_merchConfigId', value: 'b' }] },
      { merchandiseId: 'gid://v/3', quantity: 3, attributes: [{ key: '_merchConfigId', value: 'c' }] },
    ]);
  });
});

describe('cartShippabilityError', () => {
  it('names the country when the store does not sell there', () => {
    expect(cartShippabilityError(quote({ sold: false, country: 'US' }), ['tee'])).toBe("We don't ship to US yet.");
  });

  it('names the garment that cannot ship', () => {
    expect(cartShippabilityError(quote({ country: 'UA' }, { tank: false }), ['tee', 'tank'])).toBe(
      "The tank top can't be shipped to UA.",
    );
    expect(cartShippabilityError(quote(), ['tee', 'tank'])).toBeNull();
  });
});

describe('runCartCheckout', () => {
  const items = [
    { configId: 'a', quantity: 2 },
    { configId: 'b', quantity: 1 },
  ];

  it('builds one cart, writes the session and copies each quantity onto its config', async () => {
    const { deps, sessions, configUpdates, carts } = fakeDeps({ a: config('a'), b: config('b', { markFree: true }) });
    const result = await runCartCheckout(deps, UID, items, 'AU');

    expect(result).toEqual({
      checkoutUrl: 'https://shop.example/checkout/c1',
      sessionId: 'session-1',
      subtotal: { amount: '120.0', currencyCode: 'AUD' },
      total: null,
      discount: null,
      notReady: [],
    });
    expect(carts).toHaveLength(1);
    // No code: no discount and no email, exactly as before M293.
    expect(carts[0].discountCodes).toEqual([]);
    expect(carts[0].email).toBeNull();
    expect(carts[0].country).toBe('AU');
    expect(carts[0].attributes).toEqual([{ key: 'checkoutSessionId', value: 'session-1' }]);
    // No cart-level merchConfigId: that marks the multi-item shape.
    expect(carts[0].attributes.find((a) => a.key === 'merchConfigId')).toBeUndefined();
    expect(carts[0].lines.map((l) => [l.merchandiseId, l.quantity])).toEqual([
      ['gid://shopify/ProductVariant/a', 2],
      ['gid://shopify/ProductVariant/b', 1],
      [ADDON, 1],
    ]);

    expect(sessions).toEqual([
      {
        uid: UID,
        id: 'session-1',
        doc: {
          sessionId: 'session-1',
          uid: UID,
          items,
          shopifyCartId: 'gid://shopify/Cart/c1',
          checkoutUrl: 'https://shop.example/checkout/c1',
          country: 'AU',
          status: 'open',
          createdAt: 'NOW',
          updatedAt: 'NOW',
        },
      },
    ]);
    expect(configUpdates).toEqual([
      { configId: 'a', fields: { quantity: 2, checkoutSessionId: 'session-1', updatedAt: 'NOW' } },
      { configId: 'b', fields: { quantity: 1, checkoutSessionId: 'session-1', updatedAt: 'NOW' } },
    ]);
  });

  it.each<[string, CheckoutConfig | null]>([
    ["someone else's config", config('b', { userId: 'someone-else' })],
    ['an ordered config', config('b', { status: 'ordered' })],
    ['a missing mockup', config('b', { frontMockupUrl: null })],
    ['a missing config', null],
  ])('%s: names it in notReady and creates nothing', async (_name, b) => {
    const { deps, sessions, configUpdates, carts } = fakeDeps({ a: config('a'), b });
    const result = await runCartCheckout(deps, UID, items, 'AU');
    expect(result).toEqual({ checkoutUrl: null, sessionId: null, subtotal: null, notReady: ['b'] });
    expect(carts).toHaveLength(0);
    expect(sessions).toHaveLength(0);
    expect(configUpdates).toHaveLength(0);
  });

  it('an unshippable garment is refused with failed-precondition naming it', async () => {
    const { deps, carts } = fakeDeps(
      { a: config('a'), b: config('b', { variantId: 'gid://shopify/ProductVariant/tank' }) },
      { quote: async () => quote({ country: 'UA' }, { tank: false }) },
    );
    let err: CheckoutError | undefined;
    try {
      await runCartCheckout(deps, UID, items, 'UA');
    } catch (e) {
      err = e as CheckoutError;
    }
    expect(err?.code).toBe('failed-precondition');
    expect(err?.message).toBe("The tank top can't be shipped to UA.");
    expect(carts).toHaveLength(0);
  });

  it('a country the store does not sell to is refused', async () => {
    const { deps } = fakeDeps({ a: config('a'), b: config('b') }, { quote: async () => quote({ sold: false, country: 'US' }) });
    expect(await code(runCartCheckout(deps, UID, items, 'US'))).toBe('failed-precondition');
  });

  it('a shipping quote that cannot be fetched does not block the checkout', async () => {
    const { deps, carts } = fakeDeps(
      { a: config('a'), b: config('b') },
      { quote: async () => { throw new Error('Printful down'); } },
    );
    await runCartCheckout(deps, UID, items, 'AU');
    expect(carts).toHaveLength(1);
  });

  it('a mark-free design where the add-on is not sold is refused (never a free removal)', async () => {
    const { deps, carts } = fakeDeps({ a: config('a', { markFree: true }), b: config('b') }, { markFreeGid: null });
    expect(await code(runCartCheckout(deps, UID, items, 'AU'))).toBe('failed-precondition');
    expect(carts).toHaveLength(0);
  });

  it('a variant this store does not sell is refused', async () => {
    const { deps } = fakeDeps({ a: config('a'), b: config('b') }, { storeVariantGid: () => null });
    expect(await code(runCartCheckout(deps, UID, items, 'AU'))).toBe('failed-precondition');
  });
});

describe('parseCartCreateResponse', () => {
  const cart = { id: 'c', checkoutUrl: 'u' };
  it('returns the cart', () => {
    expect(parseCartCreateResponse(true, 200, { data: { cartCreate: { cart, userErrors: [] } } })).toEqual(cart);
  });
  it('maps failures to the createMerchCart codes', async () => {
    expect(await code(() => parseCartCreateResponse(false, 500, null))).toBe('internal');
    expect(await code(() => parseCartCreateResponse(true, 200, { errors: [{ message: 'x' }] }))).toBe('internal');
    expect(
      await code(() =>
        parseCartCreateResponse(true, 200, { data: { cartCreate: { cart: null, userErrors: [{ message: 'bad' }] } } }),
      ),
    ).toBe('invalid-argument');
    expect(await code(() => parseCartCreateResponse(true, 200, { data: {} }))).toBe('internal');
  });
});

describe('preparedTotal (createMerchCart prepareOnly)', () => {
  const tee = { amount: '39.95', currencyCode: 'AUD' };
  const addOn = { amount: '5.0', currencyCode: 'AUD' };
  it('is the unit price times the quantity, plus the add-on when mark-free', () => {
    expect(preparedTotal(tee, null, false, 2)).toEqual({ amount: '79.90', currencyCode: 'AUD' });
    expect(preparedTotal(tee, addOn, true, 2)).toEqual({ amount: '89.90', currencyCode: 'AUD' });
  });
  it('is null when a price is missing', () => {
    expect(preparedTotal(null, null, false, 1)).toBeNull();
    expect(preparedTotal(tee, null, true, 1)).toBeNull();
    expect(preparedTotal(tee, { amount: '5', currencyCode: 'GBP' }, true, 1)).toBeNull();
  });
});

// ── M293: discount codes ──────────────────────────────────────────────────────

describe('parseDiscountCode', () => {
  it('trims, keeps case, and treats empty as none', () => {
    expect(parseDiscountCode('  Roavvy-Owner-1 ')).toBe('Roavvy-Owner-1');
    expect(parseDiscountCode(undefined)).toBeNull();
    expect(parseDiscountCode(null)).toBeNull();
    expect(parseDiscountCode('   ')).toBeNull();
  });
  it.each([[42], ['two words'], ['x'.repeat(65)], ['café']])('refuses %p', async (raw) => {
    expect(await code(() => parseDiscountCode(raw))).toBe('invalid-argument');
  });
});

describe('runCartCheckout with a discount code (M293)', () => {
  const items = [{ configId: 'a', quantity: 2 }];
  const discounted = (applicable: boolean) => async () => ({
    id: 'gid://shopify/Cart/c2',
    checkoutUrl: 'https://shop.example/checkout/c2',
    cost: {
      subtotalAmount: { amount: '59.98', currencyCode: 'AUD' },
      totalAmount: { amount: applicable ? '0.0' : '59.98', currencyCode: 'AUD' },
    },
    discountCodes: [{ code: 'OWNER-1', applicable }],
  });

  it('puts the code and the email on the cart and reports the discount', async () => {
    const { deps, sessions, carts } = fakeDeps({ a: config('a') });
    const seen: Array<Parameters<CartCheckoutDeps['createCart']>[0]> = [];
    deps.createCart = async (v) => {
      seen.push(v);
      return discounted(true)();
    };
    const result = await runCartCheckout(deps, UID, items, 'AU', { discountCode: 'owner-1', email: 'me@example.com' });
    expect(seen[0].discountCodes).toEqual(['owner-1']);
    expect(seen[0].email).toBe('me@example.com');
    expect(result.discount).toEqual({ code: 'owner-1', applicable: true });
    expect(result.subtotal).toEqual({ amount: '59.98', currencyCode: 'AUD' });
    expect(result.total).toEqual({ amount: '0.0', currencyCode: 'AUD' });
    expect(result.checkoutUrl).toBe('https://shop.example/checkout/c2');
    expect(sessions[0].doc.discountCode).toBe('owner-1');
    expect(carts).toHaveLength(0); // the override replaced the recorder
  });

  it('a code Shopify does not apply still checks out, marked not applicable', async () => {
    const { deps } = fakeDeps({ a: config('a') });
    deps.createCart = discounted(false);
    const result = await runCartCheckout(deps, UID, items, 'AU', { discountCode: 'OWNER-1' });
    expect(result.discount).toEqual({ code: 'OWNER-1', applicable: false });
    expect(result.sessionId).toBe('session-1');
  });

  it('never sends the email without a code', async () => {
    const { deps, carts } = fakeDeps({ a: config('a') });
    await runCartCheckout(deps, UID, items, 'AU', { email: 'me@example.com' });
    expect(carts[0].email).toBeNull();
    expect(carts[0].discountCodes).toEqual([]);
  });

  it('preview prices the cart but writes no session and changes no config', async () => {
    const { deps, sessions, configUpdates } = fakeDeps({ a: config('a') });
    const seen: Array<Parameters<CartCheckoutDeps['createCart']>[0]> = [];
    deps.createCart = async (v) => {
      seen.push(v);
      return discounted(true)();
    };
    const result = await runCartCheckout(deps, UID, items, 'AU', { discountCode: 'OWNER-1', preview: true });
    expect(result).toEqual({
      checkoutUrl: null,
      sessionId: null,
      subtotal: { amount: '59.98', currencyCode: 'AUD' },
      total: { amount: '0.0', currencyCode: 'AUD' },
      discount: { code: 'OWNER-1', applicable: true },
      notReady: [],
    });
    expect(seen[0].attributes).toEqual([]); // no checkoutSessionId: never an order
    expect(sessions).toHaveLength(0);
    expect(configUpdates).toHaveLength(0);
  });

  it('preview of a cart with an unready item reports it and creates nothing', async () => {
    const { deps, carts } = fakeDeps({ a: config('a', { frontMockupUrl: null }) });
    const result = await runCartCheckout(deps, UID, items, 'AU', { discountCode: 'OWNER-1', preview: true });
    expect(result.notReady).toEqual(['a']);
    expect(carts).toHaveLength(0);
  });
});

// ── M297: each line carries the variant priced for what it prints ────────────

describe('runCartCheckout picks the priced variant from the stored print files (M297)', () => {
  const priced = (v: string, sides: 'one' | 'both') => `${v}#${sides}`;

  it('front only → one side; front and back → both; never from the request', async () => {
    const { deps, carts } = fakeDeps(
      {
        a: config('a'),
        b: config('b', { backPrintFileStoragePath: 'back_print_files/b.png' }),
        c: config('c', { frontPrintFileStoragePath: null, backPrintFileStoragePath: 'back_print_files/c.png' }),
      },
      { pricedVariantGid: priced },
    );
    await runCartCheckout(deps, UID, [
      { configId: 'a', quantity: 1 },
      { configId: 'b', quantity: 2 },
      { configId: 'c', quantity: 1 },
    ], 'AU');
    expect(carts[0].lines.map((l) => [l.merchandiseId, l.quantity])).toEqual([
      ['gid://shopify/ProductVariant/a#one', 1],
      ['gid://shopify/ProductVariant/b#both', 2],
      ['gid://shopify/ProductVariant/c#one', 1],
    ]);
  });

  it('a preview prices the same lines', async () => {
    const { deps, carts } = fakeDeps(
      { a: config('a', { backPrintFileStoragePath: 'back_print_files/a.png', markFree: true }) },
      { pricedVariantGid: priced },
    );
    await runCartCheckout(deps, UID, [{ configId: 'a', quantity: 3 }], 'AU', { preview: true });
    expect(carts[0].lines.map((l) => [l.merchandiseId, l.quantity])).toEqual([
      ['gid://shopify/ProductVariant/a#both', 3],
      [ADDON, 3],
    ]);
  });

  it('no variant at all is refused, never charged at another price', async () => {
    const { deps } = fakeDeps({ a: config('a') }, { pricedVariantGid: () => null });
    expect(await code(runCartCheckout(deps, UID, [{ configId: 'a', quantity: 1 }], 'AU'))).toBe('failed-precondition');
  });
});
