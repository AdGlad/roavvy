import {
  FulfilmentDeps,
  OrderRecord,
  PrintfulOrder,
  fulfilShopifyOrder,
  handlePrintfulOrderEvent,
  latestTracking,
  parsePrintfulEvent,
} from '../fulfilment';
import type { AdminGraphql } from '../shopifyAdmin';

// M273: a Printful shipment fulfils the Shopify order with tracking; problems
// are recorded and alerted. The webhook payload is never trusted.

const SHOPIFY_ID = '19090122506427';

const shippedOrder: PrintfulOrder = {
  id: 195160303,
  external_id: SHOPIFY_ID,
  status: 'fulfilled',
  shipments: [
    {
      id: 89655022,
      carrier: 'LPS',
      tracking_number: 'LV123456789',
      tracking_url: 'https://myorders.co/tracking/89655022/',
      status: 'shipped',
    },
  ],
};

const event = (type: string, extra: Record<string, unknown> = {}) => ({
  type,
  occurred_at: '2026-12-14T00:00:00Z',
  retries: 0,
  store_id: 17893325,
  data: { order: { id: 195160303, external_id: 'FORGED' }, ...extra },
});

type Call = { query: string; variables: Record<string, unknown> };

function fakeShopify(foStatuses: string[], userErrors: unknown[] = []) {
  const calls: Call[] = [];
  const gql: AdminGraphql = async <T>(query: string, variables: Record<string, unknown> = {}) => {
    calls.push({ query, variables });
    if (query.includes('fulfillmentOrders')) {
      return {
        order: {
          id: `gid://shopify/Order/${SHOPIFY_ID}`,
          name: '#1027',
          fulfillmentOrders: {
            nodes: foStatuses.map((status, i) => ({ id: `gid://shopify/FulfillmentOrder/${i + 1}`, status })),
          },
        },
      } as T;
    }
    return {
      fulfillmentCreate: {
        fulfillment: userErrors.length ? null : { id: 'gid://shopify/Fulfillment/1' },
        userErrors,
      },
    } as T;
  };
  return { gql, calls };
}

function deps(over: {
  order?: PrintfulOrder | null;
  record?: OrderRecord | null;
  foStatuses?: string[];
} = {}) {
  const updates: Array<{ id: string; fields: Record<string, unknown> }> = [];
  const alerts: string[] = [];
  const shopify = fakeShopify(over.foStatuses ?? ['OPEN']);
  let shopifyOpened = 0;
  const d: FulfilmentDeps = {
    getPrintfulOrder: async () => (over.order === undefined ? shippedOrder : over.order),
    findOrder: async (id) => (id === SHOPIFY_ID ? (over.record === undefined ? {} : over.record) : null),
    updateOrder: async (id, fields) => {
      updates.push({ id, fields });
    },
    shopify: async () => {
      shopifyOpened++;
      return shopify.gql;
    },
    now: () => 'NOW',
    log: () => undefined,
    alert: (m) => alerts.push(m),
  };
  return { d, updates, alerts, calls: shopify.calls, opened: () => shopifyOpened };
}

describe('parsePrintfulEvent', () => {
  it('reads the type, order id and reason', () => {
    expect(parsePrintfulEvent(event('order_failed', { reason: 'Bad file' }))).toEqual({
      type: 'order_failed',
      printfulOrderId: 195160303,
      reason: 'Bad file',
    });
  });

  it('ignores other events and junk', () => {
    expect(parsePrintfulEvent(event('mockup_task_finished'))).toBeNull();
    expect(parsePrintfulEvent({ type: 'shipment_sent', data: {} })).toBeNull();
    expect(parsePrintfulEvent('nope')).toBeNull();
    expect(parsePrintfulEvent(null)).toBeNull();
  });
});

describe('latestTracking', () => {
  it('takes the last shipment with a tracking number', () => {
    const t = latestTracking({
      ...shippedOrder,
      shipments: [
        { tracking_number: 'A', carrier: 'X' },
        { tracking_number: 'B', carrier: 'Y', tracking_url: 'u' },
        { tracking_number: null },
      ],
    });
    expect(t).toEqual({ number: 'B', url: 'u', company: 'Y' });
  });

  it('null without one', () => {
    expect(latestTracking({ ...shippedOrder, shipments: [{ tracking_number: null }] })).toBeNull();
  });
});

describe('fulfilShopifyOrder', () => {
  it('fulfils every open fulfillment order, with tracking, notifying the customer', async () => {
    const { gql, calls } = fakeShopify(['OPEN', 'CLOSED', 'IN_PROGRESS']);
    const r = await fulfilShopifyOrder(gql, SHOPIFY_ID, { number: 'N1', url: 'https://t', company: 'LPS' });
    expect(r).toBe('fulfilled');
    expect(calls[0].variables).toEqual({ id: `gid://shopify/Order/${SHOPIFY_ID}` });
    expect(calls[1].variables).toEqual({
      fulfillment: {
        lineItemsByFulfillmentOrder: [
          { fulfillmentOrderId: 'gid://shopify/FulfillmentOrder/1' },
          { fulfillmentOrderId: 'gid://shopify/FulfillmentOrder/3' },
        ],
        notifyCustomer: true,
        trackingInfo: { number: 'N1', url: 'https://t', company: 'LPS' },
      },
    });
  });

  it("'already' when nothing is open", async () => {
    const { gql, calls } = fakeShopify(['CLOSED']);
    expect(await fulfilShopifyOrder(gql, SHOPIFY_ID, { number: 'N', url: null, company: null })).toBe('already');
    expect(calls).toHaveLength(1);
  });

  it('throws on userErrors', async () => {
    const { gql } = fakeShopify(['OPEN'], [{ message: 'nope' }]);
    await expect(
      fulfilShopifyOrder(gql, SHOPIFY_ID, { number: 'N', url: null, company: null }),
    ).rejects.toThrow('fulfillmentCreate refused');
  });
});

describe('handlePrintfulOrderEvent', () => {
  it('shipment_sent fulfils Shopify and records tracking', async () => {
    const t = deps();
    expect(await handlePrintfulOrderEvent(t.d, event('shipment_sent'))).toBe('fulfilled');
    expect(t.calls.map((c) => c.query.includes('fulfillmentCreate'))).toEqual([false, true]);
    expect(t.updates).toEqual([
      {
        id: SHOPIFY_ID,
        fields: {
          fulfilmentStatus: 'shipped',
          printfulOrderStatus: 'fulfilled',
          fulfilmentUpdatedAt: 'NOW',
          carrier: 'LPS',
          trackingNumber: 'LV123456789',
          trackingUrl: 'https://myorders.co/tracking/89655022/',
          shippedAt: 'NOW',
        },
      },
    ]);
  });

  it('uses the re-read order, never the payload', async () => {
    const t = deps();
    await handlePrintfulOrderEvent(t.d, event('shipment_sent'));
    expect(t.updates[0].id).toBe(SHOPIFY_ID); // not 'FORGED'
  });

  it('a repeat delivery does not fulfil twice', async () => {
    const t = deps({ record: { fulfilmentStatus: 'shipped', trackingNumber: 'LV123456789' } });
    expect(await handlePrintfulOrderEvent(t.d, event('shipment_sent'))).toBe('already');
    expect(t.opened()).toBe(0);
    expect(t.updates).toHaveLength(0);
  });

  it('Shopify already fulfilled (by hand) is recorded, not refulfilled', async () => {
    const t = deps({ foStatuses: ['CLOSED'] });
    expect(await handlePrintfulOrderEvent(t.d, event('shipment_sent'))).toBe('already');
    expect(t.calls).toHaveLength(1);
    expect(t.updates[0].fields.fulfilmentStatus).toBe('shipped');
  });

  it('an order not in our store, or not Roavvy, is left alone', async () => {
    const a = deps({ order: null });
    expect(await handlePrintfulOrderEvent(a.d, event('shipment_sent'))).toBe('unknown_order');
    const b = deps({ record: null });
    expect(await handlePrintfulOrderEvent(b.d, event('shipment_sent'))).toBe('not_roavvy');
    expect([...a.updates, ...b.updates]).toHaveLength(0);
    expect(a.opened() + b.opened()).toBe(0);
  });

  it('a shipment without tracking alerts and changes nothing', async () => {
    const t = deps({ order: { ...shippedOrder, shipments: [] } });
    expect(await handlePrintfulOrderEvent(t.d, event('shipment_sent'))).toBe('no_tracking');
    expect(t.alerts).toHaveLength(1);
    expect(t.updates).toHaveLength(0);
  });

  it('shipment_delivered records delivery without calling Shopify', async () => {
    const t = deps();
    expect(await handlePrintfulOrderEvent(t.d, event('shipment_delivered'))).toBe('recorded');
    expect(t.opened()).toBe(0);
    expect(t.updates[0].fields).toMatchObject({ fulfilmentStatus: 'delivered', deliveredAt: 'NOW' });
  });

  it.each([
    ['order_failed', 'failed', 'failed'],
    ['order_canceled', 'canceled', 'canceled'],
    ['order_put_hold', 'onhold', 'on_hold'],
    ['shipment_returned', 'fulfilled', 'returned'],
  ])('%s records the problem and alerts, with no Shopify call', async (type, pfStatus, status) => {
    const t = deps({ order: { ...shippedOrder, status: pfStatus } });
    expect(await handlePrintfulOrderEvent(t.d, event(type, { reason: 'Why' }))).toBe('recorded');
    expect(t.opened()).toBe(0);
    expect(t.updates[0].fields).toMatchObject({ fulfilmentStatus: status, fulfilmentReason: 'Why' });
    expect(t.alerts).toHaveLength(1);
  });

  it('order_remove_hold goes back to in production, no alert', async () => {
    const t = deps({ order: { ...shippedOrder, status: 'inprocess' } });
    expect(await handlePrintfulOrderEvent(t.d, event('order_remove_hold'))).toBe('recorded');
    expect(t.updates[0].fields.fulfilmentStatus).toBe('in_production');
    expect(t.alerts).toHaveLength(0);
  });

  it('an order event Printful does not confirm is ignored', async () => {
    const t = deps({ order: { ...shippedOrder, status: 'pending' } });
    expect(await handlePrintfulOrderEvent(t.d, event('order_failed'))).toBe('mismatch');
    expect(t.updates).toHaveLength(0);
  });

  it('other events are ignored', async () => {
    const t = deps();
    expect(await handlePrintfulOrderEvent(t.d, event('mockup_task_finished'))).toBe('ignored');
  });
});
