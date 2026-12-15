// M275 — a multi-line Shopify order becomes ONE Printful order.

import { parseOrderDesigns } from '../orderDesigns';
import {
  FoundConfig,
  OrderConfig,
  OrderPipelineDeps,
  PrintFiles,
  PrintfulCreateResponse,
  ShopifyOrderPayload,
  buildPrintfulOrderBody,
  handleShopifyOrder,
} from '../orderPipeline';
import { packingSlipOrderId, printfulOrderFiles, printfulOrderItems } from '../printfulOrder';

const ADDON_GID = 'gid://shopify/ProductVariant/555';
const ORDER_ID = 7001234567890;

// ── parseOrderDesigns ─────────────────────────────────────────────────────────

describe('parseOrderDesigns', () => {
  const prop = (configId: string) => [{ name: '_merchConfigId', value: configId }];

  it('multi: one design per _merchConfigId, quantity from the garment line', () => {
    const parsed = parseOrderDesigns(
      {
        note_attributes: [{ name: 'checkoutSessionId', value: 's1' }],
        line_items: [
          { variant_id: 101, quantity: 2, properties: prop('a') },
          { variant_id: 102, quantity: 1, properties: prop('b') },
          { variant_id: 555, quantity: 1, properties: prop('b') }, // mark-free add-on
        ],
      },
      ADDON_GID,
    );
    expect(parsed).toEqual({
      shape: 'multi',
      sessionId: 's1',
      designs: [
        { configId: 'a', quantity: 2 },
        { configId: 'b', quantity: 1 },
      ],
    });
  });

  it('the add-on line never adds to the quantity, even when the add-on id is unknown', () => {
    const order = {
      line_items: [
        { variant_id: 102, quantity: 3, properties: prop('b') },
        { variant_id: 555, quantity: 3, properties: prop('b') },
      ],
    };
    expect(parseOrderDesigns(order, ADDON_GID).designs).toEqual([{ configId: 'b', quantity: 3 }]);
    expect(parseOrderDesigns(order, null).designs).toEqual([{ configId: 'b', quantity: 3 }]);
  });

  it('a line without the attribute is ignored', () => {
    const parsed = parseOrderDesigns(
      {
        line_items: [
          { variant_id: 900, quantity: 1, properties: [] },
          { variant_id: 901, quantity: 1 },
          { variant_id: 101, quantity: 1, properties: prop('a') },
        ],
      },
      ADDON_GID,
    );
    expect(parsed.designs).toEqual([{ configId: 'a', quantity: 1 }]);
  });

  it('legacy: the cart-level merchConfigId, quantity from the config', () => {
    expect(
      parseOrderDesigns(
        { note_attributes: [{ name: 'merchConfigId', value: 'legacy-1' }], line_items: [{ variant_id: 101, quantity: 1 }] },
        ADDON_GID,
      ),
    ).toEqual({ shape: 'legacy', sessionId: null, designs: [{ configId: 'legacy-1', quantity: null }] });
  });

  it('an order with neither is not a Roavvy order', () => {
    expect(parseOrderDesigns({ line_items: [{ variant_id: 1, quantity: 1 }] }, ADDON_GID).shape).toBe('none');
    expect(parseOrderDesigns({}, ADDON_GID).shape).toBe('none');
  });
});

// ── The pipeline ──────────────────────────────────────────────────────────────

const VARIANTS: Record<string, number> = {
  'gid://tee/black-m': 4017,
  'gid://tank/black-m': 8800,
  'gid://tee/white-l': 4013,
};

function cfg(configId: string, over: Partial<OrderConfig> = {}): OrderConfig {
  return {
    configId,
    userId: 'u1',
    variantId: 'gid://tee/black-m',
    quantity: 1,
    printfulOrderId: null,
    shopifyOrderId: null,
    giftSubject: null,
    giftMessage: null,
    ...over,
  };
}

const filesFor = (configId: string): PrintFiles => ({
  front: `https://signed/front/${configId}.png`,
  back: null,
  label: `https://signed/label/${configId}.png`,
});

type World = {
  configs: Record<string, FoundConfig>;
  sessions?: Record<string, boolean>;
  order?: Record<string, unknown> | null;
  files?: Record<string, PrintFiles | null>;
  printful?: { ok: boolean; status: number; data: PrintfulCreateResponse } | Error;
  apiKey?: string;
  /** Another delivery already holds the order (claimOrder answers false). */
  claimedElsewhere?: boolean;
  /** What GET /orders/@{externalId} answers. */
  printfulLookup?: string | null;
  /** M219: the Printful Orders API (PRINTFUL_ORDERS_V2); v1 by default. */
  api?: 'v1' | 'v2';
  /** M219: a v2 order created but not confirmed. */
  confirmError?: string;
};

function harness(w: World) {
  const configWrites: Array<[string, Record<string, unknown>]> = [];
  const orderWrites: Array<Record<string, unknown>> = [];
  const sessionWrites: Array<[string, string, Record<string, unknown>]> = [];
  const purchased: string[] = [];
  const bodies: Array<{ isTest: boolean; body: Record<string, unknown>; api: string }> = [];
  const alerts: string[] = [];
  const dupes: string[] = [];
  let orderDoc = w.order ?? null;
  const deps: OrderPipelineDeps = {
    markFreeVariantGid: ADDON_GID,
    findConfig: async (id) => w.configs[id] ?? null,
    sessionExists: async (uid, sid) => !!w.sessions?.[`${uid}/${sid}`],
    updateSession: async (uid, sid, fields) => {
      sessionWrites.push([uid, sid, fields]);
    },
    getOrder: async () => orderDoc,
    claimOrder: async () => !w.claimedElsewhere,
    findPrintfulOrderId: async () => w.printfulLookup ?? null,
    writeOrder: async (_id, fields) => {
      orderWrites.push(fields);
      orderDoc = { ...(orderDoc ?? {}), ...fields };
    },
    updateConfig: async (f, fields) => {
      configWrites.push([f.config.configId, fields]);
    },
    markCartItemsPurchased: async (f) => {
      purchased.push(f.config.configId);
      return 1;
    },
    linkArtwork: async () => undefined,
    printFiles: async (f) =>
      w.files && f.config.configId in w.files ? w.files[f.config.configId] : filesFor(f.config.configId),
    printfulVariantId: (v) => VARIANTS[v] ?? null,
    labelType: (v) => (v.startsWith('gid://tank') ? 'label_inside' : 'label_outside'),
    printfulApiKey: w.apiKey ?? 'key',
    logoUrl: 'https://roavvy.example/logo.png',
    printfulApi: w.api ?? 'v1',
    submitPrintfulOrder: async (isTest, body, api) => {
      bodies.push({ isTest, body, api });
      if (w.printful instanceof Error) throw w.printful;
      return {
        ...(w.printful ?? {
          ok: true,
          status: 200,
          data: { code: 200, result: { id: 555001, status: 'draft', items: [{ id: 91 }, { id: 92 }, { id: 93 }] } },
        }),
        ...(w.confirmError ? { confirmError: w.confirmError } : {}),
      };
    },
    cancelDuplicate: async (n) => {
      dupes.push(n);
      return 'none';
    },
    now: () => 'NOW',
    log: () => undefined,
    alert: (m) => alerts.push(m),
  };
  return {
    deps,
    configWrites,
    orderWrites,
    sessionWrites,
    purchased,
    bodies,
    alerts,
    dupes,
    get orderDoc() {
      return orderDoc;
    },
  };
}

const found = (c: OrderConfig, uid = 'u1'): FoundConfig => ({ uid, config: c });
const prop = (configId: string) => [{ name: '_merchConfigId', value: configId }];
const address = {
  name: 'Ada Traveller',
  address1: '1 Harbour St',
  city: 'Sydney',
  province_code: 'NSW',
  zip: '2000',
  country_code: 'AU',
  phone: '0400000000',
};

function multiOrder(lines: Array<[string, number, number?]>, extra: Partial<ShopifyOrderPayload> = {}): ShopifyOrderPayload {
  return {
    id: ORDER_ID,
    name: '#1042',
    order_number: 1042,
    note_attributes: [{ name: 'checkoutSessionId', value: 's1' }],
    line_items: lines.map(([configId, quantity, variant]) => ({
      variant_id: variant ?? 101,
      quantity,
      properties: prop(configId),
    })),
    shipping_address: address,
    total_price_set: { presentment_money: { amount: '120.00', currency_code: 'AUD' } },
    ...extra,
  };
}

describe('handleShopifyOrder — multi-design orders', () => {
  const three = () => ({
    a: found(cfg('a', { variantId: 'gid://tee/black-m', quantity: 1, giftSubject: 'For you', giftMessage: 'Enjoy' })),
    b: found(cfg('b', { variantId: 'gid://tank/black-m', quantity: 4 })),
    c: found(cfg('c', { variantId: 'gid://tee/white-l', quantity: 1 })),
  });

  it('3 designs give ONE Printful order with 3 items, the right files and quantities', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true } });
    const outcome = await handleShopifyOrder(h.deps, multiOrder([['a', 2], ['b', 1], ['b', 1, 555], ['c', 3]]));

    expect(outcome).toBe('submitted');
    expect(h.bodies).toHaveLength(1);
    const body = h.bodies[0].body as { external_id: string; items: unknown[]; gift?: unknown };
    expect(body.external_id).toBe(String(ORDER_ID));
    expect(body.items).toEqual([
      {
        variant_id: 4017,
        quantity: 2,
        files: [
          { type: 'front', url: 'https://signed/front/a.png' },
          { type: 'label_outside', url: 'https://signed/label/a.png' },
        ],
      },
      {
        // The quantity is the paid line's, not the config's (4).
        variant_id: 8800,
        quantity: 1,
        files: [
          { type: 'front', url: 'https://signed/front/b.png' },
          { type: 'label_inside', url: 'https://signed/label/b.png' },
        ],
      },
      {
        variant_id: 4013,
        quantity: 3,
        files: [
          { type: 'front', url: 'https://signed/front/c.png' },
          { type: 'label_outside', url: 'https://signed/label/c.png' },
        ],
      },
    ]);
    expect(body.gift).toEqual({ subject: 'For you', message: 'Enjoy' });

    // Every config: ordered, grouped, then submitted.
    for (const id of ['a', 'b', 'c']) {
      expect(h.configWrites).toContainEqual([
        id,
        { shopifyOrderId: String(ORDER_ID), status: 'ordered', orderGroupId: String(ORDER_ID) },
      ]);
      expect(h.configWrites).toContainEqual([id, { printfulOrderId: '555001', designStatus: 'print_file_submitted' }]);
    }
    expect(h.purchased).toEqual(['a', 'b', 'c']);

    expect(h.orderDoc).toMatchObject({
      uid: 'u1',
      shopifyOrderId: String(ORDER_ID),
      orderName: '#1042',
      items: [
        { configId: 'a', quantity: 2 },
        { configId: 'b', quantity: 1 },
        { configId: 'c', quantity: 3 },
      ],
      configIds: ['a', 'b', 'c'],
      printfulOrderId: '555001',
      printfulItems: [
        { itemId: 91, configId: 'a' },
        { itemId: 92, configId: 'b' },
        { itemId: 93, configId: 'c' },
      ],
      status: 'submitted',
      failedConfigIds: [],
      shipments: [],
      totalPrice: { amount: '120.00', currencyCode: 'AUD' },
      country: 'AU',
      checkoutSessionId: 's1',
      createdAt: 'NOW',
    });
    expect(h.sessionWrites.map(([, , f]) => f.status)).toEqual(['paid', 'submitted']);
    expect(h.sessionWrites[0]).toEqual(['u1', 's1', { status: 'paid', shopifyOrderId: String(ORDER_ID), updatedAt: 'NOW' }]);
    expect(h.dupes).toEqual(['1042']);
    expect(h.alerts).toEqual([]);
  });

  it('the webhook firing twice sends Printful one order', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true } });
    const order = multiOrder([['a', 1], ['b', 1], ['c', 1]]);
    expect(await handleShopifyOrder(h.deps, order)).toBe('submitted');
    expect(await handleShopifyOrder(h.deps, order)).toBe('already');
    expect(h.bodies).toHaveLength(1);
  });

  it('every config already sent: nothing is sent again', async () => {
    const configs = {
      a: found(cfg('a', { printfulOrderId: '1', shopifyOrderId: String(ORDER_ID) })),
      b: found(cfg('b', { printfulOrderId: '1', shopifyOrderId: String(ORDER_ID) })),
    };
    const h = harness({ configs });
    expect(await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['b', 1]]))).toBe('already');
    expect(h.bodies).toHaveLength(0);
    expect(h.alerts).toEqual([]);
  });

  it('partial failure: the good items are sent, the bad one is flagged and alerted', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true }, files: { b: null } });
    const outcome = await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['b', 1], ['c', 1]]));

    expect(outcome).toBe('partial');
    const items = (h.bodies[0].body as { items: Array<{ variant_id: number }> }).items;
    expect(items.map((i) => i.variant_id)).toEqual([4017, 4013]);
    expect(h.configWrites).toContainEqual(['b', { designStatus: 'print_file_error' }]);
    expect(h.configWrites).not.toContainEqual(['b', expect.objectContaining({ printfulOrderId: '555001' })]);
    expect(h.orderDoc).toMatchObject({
      status: 'partial',
      failedConfigIds: ['b'],
      printfulItems: [
        { itemId: 91, configId: 'a' },
        { itemId: 92, configId: 'c' },
      ],
    });
    expect(h.sessionWrites[h.sessionWrites.length - 1][2]).toEqual({
      status: 'partial',
      failedConfigIds: ['b'],
      updatedAt: 'NOW',
    });
    expect(h.alerts).toHaveLength(1);
    expect(h.alerts[0]).toContain('partial order');
    expect(h.alerts[0]).toContain(String(ORDER_ID));
    expect(h.alerts[0]).toContain('b');
  });

  it('no valid design: nothing is sent and every config records the failure', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true }, files: { a: null, b: null, c: null } });
    expect(await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['b', 1], ['c', 1]]))).toBe('failed');
    expect(h.bodies).toHaveLength(0);
    for (const id of ['a', 'b', 'c']) expect(h.configWrites).toContainEqual([id, { designStatus: 'print_file_error' }]);
    expect(h.orderDoc).toMatchObject({ status: 'failed', failedConfigIds: ['a', 'b', 'c'] });
    expect(h.sessionWrites[h.sessionWrites.length - 1][2]).toMatchObject({ status: 'failed' });
  });

  it('Printful refusing the order fails every config, as before', async () => {
    const h = harness({
      configs: three(),
      printful: { ok: false, status: 400, data: { code: 400, error: { reason: 'BadRequest', message: 'x' } } },
    });
    expect(await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['b', 1], ['c', 1]]))).toBe('failed');
    for (const id of ['a', 'b', 'c']) expect(h.configWrites).toContainEqual([id, { designStatus: 'print_file_error' }]);
    expect(h.orderDoc).toMatchObject({ status: 'failed' });
  });

  it("a config from a different account is skipped with an alert and never sent", async () => {
    const configs = { ...three(), b: found(cfg('b', { userId: 'u2' }), 'u2') };
    const h = harness({ configs, sessions: { 'u1/s1': true } });
    expect(await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['b', 1], ['c', 1]]))).toBe('submitted');
    const items = (h.bodies[0].body as { items: Array<{ variant_id: number }> }).items;
    expect(items).toHaveLength(2);
    expect(h.configWrites.map(([id]) => id)).not.toContain('b');
    expect(h.purchased).not.toContain('b');
    expect(h.orderDoc).toMatchObject({ uid: 'u1', configIds: ['a', 'c'] });
    expect(h.alerts.some((m) => m.includes('b') && m.includes('another account'))).toBe(true);
  });

  it("the session's owner wins even when another account's design comes first", async () => {
    const configs = { x: found(cfg('x', { userId: 'u2' }), 'u2'), a: found(cfg('a')) };
    const h = harness({ configs, sessions: { 'u1/s1': true } });
    await handleShopifyOrder(h.deps, multiOrder([['x', 1], ['a', 1]]));
    expect(h.orderDoc).toMatchObject({ uid: 'u1', configIds: ['a'] });
  });

  it('a missing config is skipped with an alert', async () => {
    const h = harness({ configs: { a: found(cfg('a')) } });
    expect(await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['ghost', 1]]))).toBe('submitted');
    expect(h.alerts.some((m) => m.includes('ghost'))).toBe(true);
    expect((h.bodies[0].body as { items: unknown[] }).items).toHaveLength(1);
  });

  it('a design already ordered in another Shopify order is not sent again', async () => {
    const configs = {
      a: found(cfg('a', { printfulOrderId: '99', shopifyOrderId: '123' })),
      b: found(cfg('b')),
    };
    const h = harness({ configs });
    expect(await handleShopifyOrder(h.deps, multiOrder([['a', 1], ['b', 1]]))).toBe('submitted');
    expect((h.bodies[0].body as { items: unknown[] }).items).toHaveLength(1);
    expect(h.alerts.some((m) => m.includes('already ordered'))).toBe(true);
  });

  it('a test order goes to Printful as a draft', async () => {
    const h = harness({ configs: three() });
    await handleShopifyOrder(h.deps, multiOrder([['a', 1]], { test: true }));
    expect(h.bodies[0].isTest).toBe(true);
  });

  it('a non-Roavvy order is ignored', async () => {
    const h = harness({ configs: {} });
    expect(await handleShopifyOrder(h.deps, { id: 1, line_items: [{ variant_id: 1, quantity: 1 }] })).toBe('not_roavvy');
    expect(h.orderWrites).toHaveLength(0);
  });
});

// ── Legacy regression ─────────────────────────────────────────────────────────

describe('handleShopifyOrder — legacy (1.1.x) single-design orders', () => {
  const legacyConfig = cfg('legacy-1', {
    variantId: 'gid://tee/black-m',
    quantity: 1,
    giftSubject: 'Happy birthday',
    giftMessage: 'From the road',
  });
  const legacyOrder: ShopifyOrderPayload = {
    id: ORDER_ID,
    order_number: 1007,
    test: false,
    note_attributes: [{ name: 'merchConfigId', value: 'legacy-1' }],
    line_items: [
      { variant_id: 101, quantity: 1, properties: [] },
      { variant_id: 555, quantity: 1, properties: [] },
    ],
    shipping_address: address,
  };

  /** Exactly the body shopifyOrderCreated built before M275 (index.ts at f45695c7). */
  function bodyBeforeM275(files: PrintFiles, logo: string): string {
    const shopifyOrderId = String(ORDER_ID);
    const shippingAddr = legacyOrder.shipping_address!;
    const recipient = shippingAddr
      ? {
          name: shippingAddr.name ?? '',
          address1: shippingAddr.address1 ?? '',
          address2: shippingAddr.address2 ?? '',
          city: shippingAddr.city ?? '',
          state_code: shippingAddr.province_code ?? '',
          zip: shippingAddr.zip ?? '',
          country_code: shippingAddr.country_code ?? '',
          phone: shippingAddr.phone ?? '',
        }
      : {};
    const config = legacyConfig;
    return JSON.stringify({
      external_id: shopifyOrderId,
      recipient,
      items: printfulOrderItems(4017, config.quantity, printfulOrderFiles(files.front, files.back, files.label, 'label_outside')),
      packing_slip: {
        ...(logo ? { logo_url: logo } : {}),
        message: 'Thank you for your Roavvy order! Made with your travel memories. 🌍',
        email: 'support@roavvy.com',
        store_name: 'Roavvy',
        custom_order_id: packingSlipOrderId(legacyOrder.order_number, shopifyOrderId),
      },
      ...(config.giftSubject || config.giftMessage
        ? {
            gift: {
              subject: (config.giftSubject ?? '').slice(0, 200),
              message: (config.giftMessage ?? '').slice(0, 200),
            },
          }
        : {}),
    });
  }

  it('sends exactly the Printful body it sent before M275', async () => {
    const h = harness({ configs: { 'legacy-1': found(legacyConfig) } });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('submitted');
    expect(h.bodies).toHaveLength(1);
    expect(h.bodies[0].isTest).toBe(false);
    expect(JSON.stringify(h.bodies[0].body)).toBe(
      bodyBeforeM275(filesFor('legacy-1'), 'https://roavvy.example/logo.png'),
    );
  });

  it('the body matches without a logo or a gift too', async () => {
    const plain = cfg('legacy-1', { quantity: 2 });
    const h = harness({ configs: { 'legacy-1': found(plain) } });
    h.deps.logoUrl = '';
    await handleShopifyOrder(h.deps, legacyOrder);
    const body = h.bodies[0].body;
    expect(Object.keys(body)).toEqual(['external_id', 'recipient', 'items', 'packing_slip']);
    expect(body.packing_slip).toEqual({
      message: 'Thank you for your Roavvy order! Made with your travel memories. 🌍',
      email: 'support@roavvy.com',
      store_name: 'Roavvy',
      custom_order_id: 'ROAVVY-1007',
    });
    // The quantity comes from the config; the add-on line is never an item.
    expect((body.items as Array<{ quantity: number }>)).toHaveLength(1);
    expect((body.items as Array<{ quantity: number }>)[0].quantity).toBe(2);
  });

  it('records the same config writes as before, plus the order group and a merch_orders doc', async () => {
    const h = harness({ configs: { 'legacy-1': found(legacyConfig) } });
    await handleShopifyOrder(h.deps, legacyOrder);
    expect(h.configWrites).toEqual([
      ['legacy-1', { shopifyOrderId: String(ORDER_ID), status: 'ordered', orderGroupId: String(ORDER_ID) }],
      ['legacy-1', { printfulOrderId: '555001', designStatus: 'print_file_submitted' }],
    ]);
    expect(h.purchased).toEqual(['legacy-1']);
    expect(h.orderDoc).toMatchObject({
      uid: 'u1',
      items: [{ configId: 'legacy-1', quantity: 1 }],
      configIds: ['legacy-1'],
      status: 'submitted',
      orderName: '#1007',
      checkoutSessionId: null,
    });
    expect(h.sessionWrites).toEqual([]);
  });

  it('a config that already has a Printful order is not sent again', async () => {
    const h = harness({ configs: { 'legacy-1': found(cfg('legacy-1', { printfulOrderId: '42' })) } });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('already');
    expect(h.bodies).toHaveLength(0);
    expect(h.configWrites).toEqual([]);
  });

  it('an unknown config is acknowledged and ignored, as before', async () => {
    const h = harness({ configs: {} });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('not_found');
    expect(h.orderWrites).toHaveLength(0);
  });

  it('a missing print file records print_file_error and sends nothing', async () => {
    const h = harness({ configs: { 'legacy-1': found(legacyConfig) }, files: { 'legacy-1': null } });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('failed');
    expect(h.bodies).toHaveLength(0);
    expect(h.configWrites).toContainEqual(['legacy-1', { designStatus: 'print_file_error' }]);
  });

  it('no Printful key records print_file_error and sends nothing', async () => {
    const h = harness({ configs: { 'legacy-1': found(legacyConfig) }, apiKey: '' });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('failed');
    expect(h.bodies).toHaveLength(0);
    expect(h.configWrites).toContainEqual(['legacy-1', { designStatus: 'print_file_error' }]);
  });

  it('a thrown Printful request records print_file_error', async () => {
    const h = harness({ configs: { 'legacy-1': found(legacyConfig) }, printful: new Error('network') });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('failed');
    expect(h.configWrites).toContainEqual(['legacy-1', { designStatus: 'print_file_error' }]);
  });

  it('OR-13 (already exists at Printful) counts as success and stores Printful\'s real id', async () => {
    const h = harness({
      configs: { 'legacy-1': found(legacyConfig) },
      printful: { ok: false, status: 400, data: { code: 400, error: { api_error_code: 'OR-13' } } },
      printfulLookup: '195623980',
    });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('submitted');
    expect(h.configWrites).toContainEqual(['legacy-1', { printfulOrderId: '195623980', designStatus: 'print_file_submitted' }]);
  });

  it('OR-13 with no id from Printful never stores a placeholder id', async () => {
    const h = harness({
      configs: { 'legacy-1': found(legacyConfig) },
      printful: { ok: false, status: 400, data: { code: 400, error: { api_error_code: 'OR-13' } } },
      printfulLookup: null,
    });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('submitted');
    expect(h.configWrites).toContainEqual(['legacy-1', { designStatus: 'print_file_submitted' }]);
    expect(JSON.stringify(h.configWrites)).not.toContain('unknown');
    expect(h.alerts.some((a) => a.includes('could not be found'))).toBe(true);
  });

  it('a duplicate delivery that loses the claim sends nothing (Shopify order #1007, 2026-12-14)', async () => {
    const h = harness({ configs: { 'legacy-1': found(legacyConfig) }, claimedElsewhere: true });
    expect(await handleShopifyOrder(h.deps, legacyOrder)).toBe('already');
    expect(h.bodies).toHaveLength(0);
    expect(h.configWrites).toHaveLength(0);
    expect(h.orderWrites).toHaveLength(0);
  });
});

describe('buildPrintfulOrderBody', () => {
  it('flattens one item per design, never an add-on line', () => {
    const body = buildPrintfulOrderBody({
      shopifyOrderId: '1',
      orderNumber: 7,
      recipient: {},
      designs: [
        { printfulVariantId: 1, quantity: 2, files: [{ type: 'front', url: 'f1' }] },
        { printfulVariantId: 2, quantity: 1, files: [{ type: 'back', url: 'b2' }] },
      ],
      logoUrl: '',
      gift: null,
    });
    expect(body.items).toEqual([
      { variant_id: 1, quantity: 2, files: [{ type: 'front', url: 'f1' }] },
      { variant_id: 2, quantity: 1, files: [{ type: 'back', url: 'b2' }] },
    ]);
    expect(body).not.toHaveProperty('gift');
  });
});

// ── M219: Printful v2 orders (PRINTFUL_ORDERS_V2) ─────────────────────────────

describe('handleShopifyOrder — Printful v2 (M219)', () => {
  const three = () => ({
    a: found(cfg('a', { variantId: 'gid://tee/black-m', quantity: 1, giftSubject: 'For you', giftMessage: 'Enjoy' })),
    b: found(cfg('b', { variantId: 'gid://tank/black-m', quantity: 4 })),
    c: found(cfg('c', { variantId: 'gid://tee/white-l', quantity: 1 })),
  });
  const order = () => multiOrder([['a', 2], ['b', 1], ['c', 3]]);

  it('v1 by default: the v1 body goes to the v1 API', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true } });
    await handleShopifyOrder(h.deps, order());
    expect(h.bodies[0].api).toBe('v1');
    expect(h.bodies[0].body).toHaveProperty('items');
    expect(h.orderDoc).not.toHaveProperty('printfulApi');
  });

  it('v2: the same files on the same placements as v1, and the same record writes', async () => {
    const v1 = harness({ configs: three(), sessions: { 'u1/s1': true } });
    const v2 = harness({ configs: three(), sessions: { 'u1/s1': true }, api: 'v2' });
    expect(await handleShopifyOrder(v1.deps, order())).toBe('submitted');
    expect(await handleShopifyOrder(v2.deps, order())).toBe('submitted');

    expect(v2.bodies[0].api).toBe('v2');
    const v1Items = (v1.bodies[0].body as { items: Array<{ variant_id: number; quantity: number; files: Array<{ type: string; url: string }> }> }).items;
    const v2Body = v2.bodies[0].body as {
      external_id: string;
      order_items: Array<{ catalog_variant_id: number; quantity: number; placements: Array<{ placement: string; layers: Array<{ url: string }> }> }>;
      customization: { packing_slip: unknown; gift: unknown };
    };
    expect(v2Body.external_id).toBe(String(ORDER_ID));
    expect(
      v2Body.order_items.map((i) => ({
        variant_id: i.catalog_variant_id,
        quantity: i.quantity,
        files: i.placements.map((p) => ({ type: p.placement, url: p.layers[0].url })),
      })),
    ).toEqual(v1Items);
    expect(v2Body.customization.packing_slip).toEqual((v1.bodies[0].body as { packing_slip: unknown }).packing_slip);
    expect(v2Body.customization.gift).toEqual({ subject: 'For you', message: 'Enjoy' });

    expect(v2.configWrites).toEqual(v1.configWrites);
    expect(v2.orderDoc).toEqual({ ...v1.orderDoc, printfulApi: 'v2' });
    expect(v2.dupes).toEqual(['1042']);
    expect(v2.alerts).toEqual([]);
  });

  it('v2 partial failure behaves as v1', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true }, files: { b: null }, api: 'v2' });
    expect(await handleShopifyOrder(h.deps, order())).toBe('partial');
    const items = (h.bodies[0].body as { order_items: Array<{ catalog_variant_id: number }> }).order_items;
    expect(items.map((i) => i.catalog_variant_id)).toEqual([4017, 4013]);
    expect(h.orderDoc).toMatchObject({ status: 'partial', failedConfigIds: ['b'], printfulApi: 'v2' });
  });

  it('v2 duplicate external_id (normalised to OR-13) looks the order up and stores the real id', async () => {
    const h = harness({
      configs: three(),
      sessions: { 'u1/s1': true },
      api: 'v2',
      printful: { ok: false, status: 400, data: { code: 400, error: { api_error_code: 'OR-13' } } },
      printfulLookup: '195959746',
    });
    expect(await handleShopifyOrder(h.deps, order())).toBe('submitted');
    expect(h.orderDoc).toMatchObject({ printfulOrderId: '195959746', status: 'submitted' });
  });

  it('v2 created but not confirmed: recorded and alerted, the order id is still stored', async () => {
    const h = harness({ configs: three(), sessions: { 'u1/s1': true }, api: 'v2', confirmError: 'HTTP 400 nope' });
    expect(await handleShopifyOrder(h.deps, order())).toBe('submitted');
    expect(h.orderDoc).toMatchObject({ printfulOrderId: '555001', printfulConfirmError: 'HTTP 400 nope' });
    expect(h.alerts.some((a) => a.includes('NOT confirmed'))).toBe(true);
  });

  it('v2 refusal fails every config, as v1', async () => {
    const h = harness({
      configs: three(),
      api: 'v2',
      printful: { ok: false, status: 400, data: { code: 400, error: { reason: 'BadRequest', message: 'x' } } },
    });
    expect(await handleShopifyOrder(h.deps, order())).toBe('failed');
    for (const id of ['a', 'b', 'c']) expect(h.configWrites).toContainEqual([id, { designStatus: 'print_file_error' }]);
  });
});
