// M219 — Printful v2 orders behind PRINTFUL_ORDERS_V2 (ADR-186 decision 4).
//
// The v2 order must carry exactly the files the v1 order carries, on the same
// placements, for every garment and shape; drafts stay drafts; the response
// is read the same way as v1's (ids, items, the OR-13 duplicate).

import { GARMENT_PLACEMENTS } from '../garments';
import { PRINTFUL_VARIANT_IDS } from '../printDimensions';
import { RIB_PRINTFUL_VARIANT_IDS, TANK_PRINTFUL_VARIANT_IDS } from '../garments';
import {
  PrintfulDesign,
  buildPrintfulOrderBody,
  buildPrintfulOrderBodyV2,
} from '../orderPipeline';
import {
  PrintfulFile,
  printfulOrderFiles,
  printfulV2OrderItems,
  printfulV2Placements,
  v2PlacementName,
} from '../printfulOrder';
import {
  PRINTFUL_V2_ORDERS_URL,
  confirmPrintfulV2Order,
  isV2DuplicateExternalId,
  normalizeV2CreateResponse,
  submitPrintfulOrderV2,
} from '../printfulV2';
import { printfulOrdersApi, printfulShouldConfirm } from '../env';

// ── Parity: v1 files ⇔ v2 placements ─────────────────────────────────────────

const FRONT = 'https://signed/front.png?sig=1';
const BACK = 'https://signed/back.png?sig=2';
const LABEL = 'https://signed/label.png?sig=3';

const TEE = 505; // Gildan 64000 Black / M (v1 variant_id = v2 catalog_variant_id)
const TANK = TANK_PRINTFUL_VARIANT_IDS['roavvy:tank:Black:M'];
const RIB = RIB_PRINTFUL_VARIANT_IDS['roavvy:rib:Black:M'];

/** What a v1 item's files say, as [placement, url] pairs. */
const v1Pairs = (files: PrintfulFile[]) => files.map((f) => [v2PlacementName(f.type), f.url]);

function designFor(variant: number, garment: 'tee' | 'tank' | 'rib', front: string | null, back: string | null, label: string | null, quantity = 1): PrintfulDesign {
  return {
    printfulVariantId: variant,
    quantity,
    files: printfulOrderFiles(front, back, label, GARMENT_PLACEMENTS[garment].label),
  };
}

const ARGS = {
  shopifyOrderId: '7752746860633',
  orderNumber: 1042,
  recipient: {
    name: 'Ada Traveller',
    address1: '1 Harbour St',
    address2: '',
    city: 'Sydney',
    state_code: 'NSW',
    zip: '2000',
    country_code: 'AU',
    phone: '',
  },
  logoUrl: 'https://roavvy.example/logo.png',
  gift: { subject: 'For you', message: 'Enjoy' },
};

const CASES: Array<[string, PrintfulDesign[], Array<Array<[string, string]>>]> = [
  ['tee one-side (front + mark label)', [designFor(TEE, 'tee', FRONT, null, LABEL)], [[['front', FRONT], ['label_outside', LABEL]]]],
  ['tee front + back (no label: the mark is in the back file)', [designFor(TEE, 'tee', FRONT, BACK, LABEL)], [[['front', FRONT], ['back', BACK]]]],
  ['tee mark-free (no label file)', [designFor(TEE, 'tee', FRONT, null, null)], [[['front', FRONT]]]],
  ['tee back only', [designFor(TEE, 'tee', null, BACK, LABEL)], [[['back', BACK]]]],
  ['tank one-side (inside label)', [designFor(TANK, 'tank', FRONT, null, LABEL)], [[['front', FRONT], ['label_inside', LABEL]]]],
  ['tank front + back', [designFor(TANK, 'tank', FRONT, BACK, LABEL)], [[['front', FRONT], ['back', BACK]]]],
  ['rib one-side', [designFor(RIB, 'rib', FRONT, null, LABEL)], [[['front', FRONT], ['label_outside', LABEL]]]],
  ['rib front + back', [designFor(RIB, 'rib', FRONT, BACK, LABEL)], [[['front', FRONT], ['back', BACK]]]],
  [
    'multi-item (tee x2, tank, mark-free rib)',
    [
      designFor(TEE, 'tee', FRONT, BACK, LABEL, 2),
      designFor(TANK, 'tank', FRONT, null, LABEL),
      designFor(RIB, 'rib', FRONT, null, null, 3),
    ],
    [
      [['front', FRONT], ['back', BACK]],
      [['front', FRONT], ['label_inside', LABEL]],
      [['front', FRONT]],
    ],
  ],
];

describe('v1 and v2 order bodies carry the same files on the same placements', () => {
  test.each(CASES)('%s', (_, designs, expected) => {
    const v1 = buildPrintfulOrderBody({ ...ARGS, designs }) as {
      items: Array<{ variant_id: number; quantity: number; files: PrintfulFile[] }>;
    };
    const v2 = buildPrintfulOrderBodyV2({ ...ARGS, designs }) as {
      order_items: Array<{
        source: string;
        catalog_variant_id: number;
        quantity: number;
        placements: Array<{ placement: string; technique: string; layers: Array<{ type: string; url: string }> }>;
      }>;
    };
    expect(v2.order_items).toHaveLength(v1.items.length);
    v1.items.forEach((item, i) => {
      const v2Item = v2.order_items[i];
      expect(v2Item.source).toBe('catalog');
      expect(v2Item.catalog_variant_id).toBe(item.variant_id);
      expect(v2Item.quantity).toBe(item.quantity);
      const v2Pairs = v2Item.placements.map((p) => {
        expect(p.technique).toBe('dtg');
        expect(p.layers).toHaveLength(1);
        expect(p.layers[0].type).toBe('file');
        return [p.placement, p.layers[0].url];
      });
      // The same URLs (byte-identical strings), the same placements, same order.
      expect(v2Pairs).toEqual(v1Pairs(item.files));
      expect(v2Pairs).toEqual(expected[i]);
    });
  });

  it('every v1 label type the garments use is a v2 placement of the same name', () => {
    for (const g of Object.values(GARMENT_PLACEMENTS)) expect(v2PlacementName(g.label)).toBe(g.label);
    expect(v2PlacementName('default')).toBe('front');
  });

  it('the label is never sent with a back file, on either API', () => {
    const files = printfulOrderFiles(FRONT, BACK, LABEL, 'label_inside');
    expect(printfulV2Placements(files).map((p) => p.placement)).toEqual(['front', 'back']);
  });

  it('the tee variant ids are v2 catalog variant ids', () => {
    expect(printfulV2OrderItems(PRINTFUL_VARIANT_IDS['gid://shopify/ProductVariant/47577103499451'], 1, [])[0])
      .toMatchObject({ source: 'catalog', catalog_variant_id: 505 });
  });
});

describe('buildPrintfulOrderBodyV2', () => {
  const designs = [designFor(TEE, 'tee', FRONT, null, LABEL)];

  it('the same external id, recipient, packing slip and gift as v1, under customization', () => {
    const v1 = buildPrintfulOrderBody({ ...ARGS, designs });
    const v2 = buildPrintfulOrderBodyV2({ ...ARGS, designs });
    expect(Object.keys(v2)).toEqual(['external_id', 'recipient', 'order_items', 'customization']);
    expect(v2.external_id).toBe(v1.external_id);
    expect(v2.recipient).toEqual(v1.recipient);
    expect(v2.customization).toEqual({ packing_slip: v1.packing_slip, gift: v1.gift });
    expect((v2.customization as { packing_slip: Record<string, string> }).packing_slip).toEqual({
      logo_url: 'https://roavvy.example/logo.png',
      message: 'Thank you for your Roavvy order! Made with your travel memories. 🌍',
      email: 'support@roavvy.com',
      store_name: 'Roavvy',
      custom_order_id: 'ROAVVY-1042',
    });
  });

  it('no gift and no logo: neither is sent', () => {
    const v2 = buildPrintfulOrderBodyV2({ ...ARGS, designs, gift: null, logoUrl: '' });
    expect(v2.customization).toEqual({
      packing_slip: {
        message: 'Thank you for your Roavvy order! Made with your travel memories. 🌍',
        email: 'support@roavvy.com',
        store_name: 'Roavvy',
        custom_order_id: 'ROAVVY-1042',
      },
    });
  });

  it('never sends a confirm flag or v1 keys (v2 orders are always drafts first)', () => {
    const v2 = buildPrintfulOrderBodyV2({ ...ARGS, designs });
    expect(v2).not.toHaveProperty('items');
    expect(v2).not.toHaveProperty('confirm');
    expect(v2).not.toHaveProperty('packing_slip');
  });
});

// ── Response normalisation ───────────────────────────────────────────────────

describe('normalizeV2CreateResponse', () => {
  it('a created order reads as v1 code 200 with its id and item ids', () => {
    expect(
      normalizeV2CreateResponse(200, {
        data: { id: 195959746, status: 'draft', order_items: [{ id: 196544008 }, { id: 196544009 }] },
      }),
    ).toEqual({ code: 200, result: { id: 195959746, status: 'draft', items: [{ id: 196544008 }, { id: 196544009 }] } });
  });

  it("v2's duplicate external_id refusal is v1's OR-13", () => {
    const body = {
      data: 'External ID validation error. external_id must be unique per store, 7001 is already used by store 19154001',
      error: {
        reason: 'BadRequest',
        message: 'External ID validation error. external_id must be unique per store, 7001 is already used by store 19154001',
      },
    };
    expect(isV2DuplicateExternalId(400, body)).toBe(true);
    expect(normalizeV2CreateResponse(400, body).error?.api_error_code).toBe('OR-13');
  });

  it('any other refusal is an error without OR-13', () => {
    const r = normalizeV2CreateResponse(400, { error: { reason: 'BadRequest', message: 'Invalid placement' } });
    expect(r.code).toBe(400);
    expect(r.error).toEqual({ reason: 'BadRequest', message: 'Invalid placement' });
    expect(isV2DuplicateExternalId(500, { error: { message: 'external_id must be unique' } })).toBe(false);
  });

  it('a 200 without an id is not a success', () => {
    expect(normalizeV2CreateResponse(200, {}).code).toBe(200);
    expect(normalizeV2CreateResponse(200, {}).result).toBeUndefined();
    expect(normalizeV2CreateResponse(200, {}).error).toBeDefined();
  });
});

// ── Submit + confirm ─────────────────────────────────────────────────────────

type Call = { url: string; method: string; body?: string };

function fakeFetch(routes: Array<(c: Call) => { status: number; json: unknown } | undefined>) {
  const calls: Call[] = [];
  const fn = (async (url: string, init?: RequestInit) => {
    const call: Call = { url, method: init?.method ?? 'GET', body: init?.body as string | undefined };
    calls.push(call);
    for (const r of routes) {
      const hit = r(call);
      if (hit) {
        return { ok: hit.status >= 200 && hit.status < 300, status: hit.status, json: async () => hit.json } as Response;
      }
    }
    return { ok: false, status: 404, json: async () => ({}) } as Response;
  }) as unknown as typeof fetch;
  return { fn, calls };
}

const created = (c: Call) =>
  c.method === 'POST' && c.url === PRINTFUL_V2_ORDERS_URL
    ? { status: 200, json: { data: { id: 42, status: 'draft', order_items: [{ id: 7 }] } } }
    : undefined;
const itemsProcessed = (c: Call) =>
  c.url.endsWith('/order-items') ? { status: 200, json: { data: [{ placements: [{ placement: 'front' }] }] } } : undefined;
const BODY = { external_id: '7001', order_items: [] };
const FAST = { pollMs: 0, pollTries: 3 };

describe('submitPrintfulOrderV2', () => {
  it('a draft: one POST /v2/orders and nothing else (never a confirmation)', async () => {
    const f = fakeFetch([created]);
    const r = await submitPrintfulOrderV2(f.fn, 'k', BODY, false, FAST);
    expect(f.calls.map((c) => `${c.method} ${c.url}`)).toEqual([`POST ${PRINTFUL_V2_ORDERS_URL}`]);
    expect(JSON.parse(f.calls[0].body!)).toEqual(BODY);
    expect(r).toEqual({ ok: true, status: 200, data: { code: 200, result: { id: 42, status: 'draft', items: [{ id: 7 }] } } });
  });

  it('confirm: waits for the cost calculation, then POSTs the confirmation', async () => {
    let reads = 0;
    const f = fakeFetch([
      created,
      (c) =>
        c.method === 'GET' && c.url === `${PRINTFUL_V2_ORDERS_URL}/42`
          ? { status: 200, json: { data: { id: 42, status: 'draft', costs: { calculation_status: ++reads > 1 ? 'done' : 'calculating' } } } }
          : undefined,
      itemsProcessed,
      (c) => (c.method === 'POST' && c.url === `${PRINTFUL_V2_ORDERS_URL}/42/confirmation` ? { status: 200, json: { data: {} } } : undefined),
    ]);
    const r = await submitPrintfulOrderV2(f.fn, 'k', BODY, true, FAST);
    expect(r.confirmError).toBeUndefined();
    expect(f.calls.map((c) => c.method + ' ' + c.url.replace(PRINTFUL_V2_ORDERS_URL, ''))).toEqual([
      'POST ',
      'GET /42',
      'GET /42',
      'GET /42/order-items',
      'POST /42/confirmation',
    ]);
  });

  it('confirm: also waits until every item has its placements processed', async () => {
    let itemReads = 0;
    const f = fakeFetch([
      created,
      (c) =>
        c.url === `${PRINTFUL_V2_ORDERS_URL}/42/order-items`
          ? { status: 200, json: { data: [{ placements: ++itemReads > 1 ? [{}] : [] }] } }
          : undefined,
      (c) => (c.method === 'GET' && c.url === `${PRINTFUL_V2_ORDERS_URL}/42` ? { status: 200, json: { data: { id: 42, status: 'draft', costs: { calculation_status: 'done' } } } } : undefined),
      (c) => (c.url.endsWith('/42/confirmation') ? { status: 200, json: {} } : undefined),
    ]);
    await submitPrintfulOrderV2(f.fn, 'k', BODY, true, FAST);
    expect(itemReads).toBe(2);
    expect(f.calls[f.calls.length - 1].url).toBe(`${PRINTFUL_V2_ORDERS_URL}/42/confirmation`);
  });

  it('a failed confirmation is retried once, then reported (the draft id is still returned)', async () => {
    const f = fakeFetch([
      created,
      itemsProcessed,
      (c) => (c.method === 'GET' ? { status: 200, json: { data: { id: 42, status: 'draft', costs: { calculation_status: 'done' } } } } : undefined),
      (c) => (c.url.endsWith('/confirmation') ? { status: 400, json: { error: { message: 'Cannot confirm' } } } : undefined),
    ]);
    const r = await submitPrintfulOrderV2(f.fn, 'k', BODY, true, FAST);
    expect(r.data.result?.id).toBe(42);
    expect(r.confirmError).toBe('HTTP 400 Cannot confirm');
    expect(f.calls.filter((c) => c.url.endsWith('/confirmation'))).toHaveLength(2);
  });

  it('duplicate external_id with confirm: the existing draft is found by @external_id and confirmed', async () => {
    const f = fakeFetch([
      (c) =>
        c.method === 'POST' && c.url === PRINTFUL_V2_ORDERS_URL
          ? { status: 400, json: { error: { reason: 'BadRequest', message: 'external_id must be unique per store, 7001 is already used' } } }
          : undefined,
      itemsProcessed,
      (c) => (c.url === `${PRINTFUL_V2_ORDERS_URL}/@7001` ? { status: 200, json: { data: { id: 42, status: 'draft', costs: { calculation_status: 'done' } } } } : undefined),
      (c) => (c.url === `${PRINTFUL_V2_ORDERS_URL}/42/confirmation` ? { status: 200, json: {} } : undefined),
    ]);
    const r = await submitPrintfulOrderV2(f.fn, 'k', BODY, true, FAST);
    expect(r.data.error?.api_error_code).toBe('OR-13');
    expect(r.confirmError).toBeUndefined();
    expect(f.calls.some((c) => c.url === `${PRINTFUL_V2_ORDERS_URL}/42/confirmation`)).toBe(true);
  });

  it('duplicate external_id of an order already confirmed: nothing is confirmed again', async () => {
    const f = fakeFetch([
      (c) => (c.method === 'POST' && c.url === PRINTFUL_V2_ORDERS_URL ? { status: 400, json: { error: { message: 'external_id must be unique' } } } : undefined),
      (c) => (c.method === 'GET' ? { status: 200, json: { data: { id: 42, status: 'pending' } } } : undefined),
    ]);
    const r = await submitPrintfulOrderV2(f.fn, 'k', BODY, true, FAST);
    expect(r.confirmError).toBeUndefined();
    expect(f.calls.some((c) => c.url.endsWith('/confirmation'))).toBe(false);
  });

  it('a refused order is never confirmed', async () => {
    const f = fakeFetch([(c) => (c.method === 'POST' ? { status: 400, json: { error: { message: 'Invalid placement' } } } : undefined)]);
    const r = await submitPrintfulOrderV2(f.fn, 'k', BODY, true, FAST);
    expect(r.ok).toBe(false);
    expect(f.calls).toHaveLength(1);
  });

  it('confirmPrintfulV2Order still confirms when the cost calculation never reports done', async () => {
    const f = fakeFetch([
      (c) => (c.method === 'GET' ? { status: 200, json: { data: { id: 42, status: 'draft', costs: { calculation_status: 'calculating' } } } } : undefined),
      (c) => (c.url.endsWith('/42/confirmation') ? { status: 200, json: {} } : undefined),
    ]);
    expect(await confirmPrintfulV2Order(f.fn, 'k', 42, FAST)).toBeNull();
    expect(f.calls.filter((c) => c.method === 'GET')).toHaveLength(3);
  });
});

// ── The flag and the confirm rule ────────────────────────────────────────────

describe('PRINTFUL_ORDERS_V2 and the confirm rule', () => {
  const KEYS = ['GCLOUD_PROJECT', 'GCP_PROJECT', 'ROAVVY_ENV', 'PRINTFUL_CONFIRM_ORDERS', 'PRINTFUL_ORDERS_V2'];
  const saved: Record<string, string | undefined> = {};
  beforeAll(() => KEYS.forEach((k) => (saved[k] = process.env[k])));
  afterEach(() => KEYS.forEach((k) => (saved[k] === undefined ? delete process.env[k] : (process.env[k] = saved[k]))));
  const setEnv = (vars: Record<string, string>) => {
    KEYS.forEach((k) => delete process.env[k]);
    Object.assign(process.env, vars);
  };

  it('v1 by default, when off, or unreadable; v2 only when on', () => {
    setEnv({});
    expect(printfulOrdersApi()).toBe('v1');
    setEnv({ PRINTFUL_ORDERS_V2: 'false' });
    expect(printfulOrdersApi()).toBe('v1');
    setEnv({ PRINTFUL_ORDERS_V2: 'true' });
    expect(printfulOrdersApi()).toBe('v2');
  });

  it('v2 confirms exactly when v1 would: prod + PRINTFUL_CONFIRM_ORDERS + not a test order', () => {
    setEnv({ GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'prod', PRINTFUL_CONFIRM_ORDERS: 'true' });
    expect(printfulShouldConfirm(false)).toBe(true);
    expect(printfulShouldConfirm(true)).toBe(false);
    setEnv({ GCLOUD_PROJECT: 'roavvy-prod', ROAVVY_ENV: 'prod', PRINTFUL_CONFIRM_ORDERS: 'false' });
    expect(printfulShouldConfirm(false)).toBe(false);
    setEnv({ GCLOUD_PROJECT: 'roavvy-dev', ROAVVY_ENV: 'prod', PRINTFUL_CONFIRM_ORDERS: 'true', PRINTFUL_ORDERS_V2: 'true' });
    expect(printfulShouldConfirm(false)).toBe(false);
  });
});
