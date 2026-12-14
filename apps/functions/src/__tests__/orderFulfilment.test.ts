// M276 — tracking and status for every design in a multi-design order.

import { FulfilmentDeps, PrintfulOrder, handlePrintfulOrderEvent } from '../fulfilment';
import { MerchOrderDoc, planFulfilmentWrites, shipmentConfigIds, shipmentMillis } from '../orderFulfilment';
import type { AdminGraphql } from '../shopifyAdmin';

const SHOPIFY_ID = '7001234567890';
const PRINTFUL_ID = 555001;

const doc: MerchOrderDoc = {
  uid: 'u1',
  configIds: ['a', 'b', 'c'],
  printfulItems: [
    { itemId: 91, configId: 'a' },
    { itemId: 92, configId: 'b' },
    { itemId: 93, configId: 'c' },
  ],
};

const parcel = (n: string, itemIds?: number[], extra: Record<string, unknown> = {}) => ({
  id: Number(n.replace(/\D/g, '')) || 1,
  carrier: 'AUSPOST',
  tracking_number: n,
  tracking_url: `https://track.example/${n}`,
  status: 'shipped',
  shipped_at: 1765670400,
  ...(itemIds ? { items: itemIds.map((item_id) => ({ item_id, quantity: 1 })) } : {}),
  ...extra,
});

const printfulOrder = (shipments: PrintfulOrder['shipments'], status = 'fulfilled'): PrintfulOrder => ({
  id: PRINTFUL_ID,
  external_id: SHOPIFY_ID,
  status,
  shipments,
});

const event = (type: string, extra: Record<string, unknown> = {}) => ({
  type,
  data: { order: { id: PRINTFUL_ID }, ...extra },
});

/** A Firestore stand-in that applies the fan-out like index.ts does. */
function world(order: PrintfulOrder, orderDoc: MerchOrderDoc | null = doc) {
  const docs: Record<string, Record<string, unknown>> = { order: { ...(orderDoc ?? {}) } };
  for (const id of orderDoc?.configIds ?? []) docs[`config/${id}`] = {};
  for (const id of orderDoc?.configIds ?? []) docs[`cart/${id}`] = {};
  const fulfilments: unknown[] = [];
  const alerts: string[] = [];
  const gql: AdminGraphql = async <T>(query: string, variables: Record<string, unknown> = {}) => {
    if (query.includes('fulfillmentOrders')) {
      const open = fulfilments.length === 0;
      return {
        order: {
          id: `gid://shopify/Order/${SHOPIFY_ID}`,
          name: '#1042',
          fulfillmentOrders: { nodes: [{ id: 'gid://shopify/FulfillmentOrder/1', status: open ? 'OPEN' : 'CLOSED' }] },
        },
      } as T;
    }
    fulfilments.push(variables);
    return { fulfillmentCreate: { fulfillment: { id: 'f1' }, userErrors: [] } } as T;
  };
  const deps: FulfilmentDeps = {
    getPrintfulOrder: async () => order,
    findOrder: async () => ({
      fulfilmentStatus: (docs.order.fulfilmentStatus as string) ?? null,
      trackingNumber: (docs.order.trackingNumber as string) ?? null,
    }),
    updateOrder: async (_id, fields, o) => {
      const w = planFulfilmentWrites(docs.order as unknown as MerchOrderDoc, fields, o, (ms) => `T${ms}`, 'NOW');
      Object.assign(docs.order, w.orderFields);
      for (const [id, f] of Object.entries(w.configFields)) {
        Object.assign(docs[`config/${id}`], f);
        Object.assign(docs[`cart/${id}`], f);
      }
    },
    shopify: async () => gql,
    now: () => 'NOW',
    log: () => undefined,
    alert: (m) => alerts.push(m),
  };
  return { deps, docs, fulfilments, alerts };
}

describe('shipment_sent for a 3-design order', () => {
  it('one parcel: all 3 configs, their cart items and the order doc are shipped', async () => {
    const w = world(printfulOrder([parcel('TRK1', [91, 92, 93])]));
    expect(await handlePrintfulOrderEvent(w.deps, event('shipment_sent'))).toBe('fulfilled');

    for (const id of ['a', 'b', 'c']) {
      for (const where of ['config', 'cart']) {
        expect(w.docs[`${where}/${id}`]).toMatchObject({
          fulfilmentStatus: 'shipped',
          carrier: 'AUSPOST',
          trackingNumber: 'TRK1',
          trackingUrl: 'https://track.example/TRK1',
          shippedAt: 'NOW',
        });
      }
    }
    expect(w.docs.order).toMatchObject({
      fulfilmentStatus: 'shipped',
      trackingNumber: 'TRK1',
      shipments: [
        {
          carrier: 'AUSPOST',
          trackingNumber: 'TRK1',
          trackingUrl: 'https://track.example/TRK1',
          configIds: ['a', 'b', 'c'],
          shippedAt: 'T1765670400000',
        },
      ],
    });
    // Shopify is fulfilled once, for every open fulfillment order.
    expect(w.fulfilments).toHaveLength(1);
  });

  it('a parcel without item details covers every design', async () => {
    const w = world(printfulOrder([parcel('TRK1')]));
    await handlePrintfulOrderEvent(w.deps, event('shipment_sent'));
    expect(w.docs.order.fulfilmentStatus).toBe('shipped');
    for (const id of ['a', 'b', 'c']) expect(w.docs[`config/${id}`].trackingNumber).toBe('TRK1');
  });

  it('a split shipment gives "partly_shipped", with tracking only on the designs in it', async () => {
    const w = world(printfulOrder([parcel('TRK1', [91, 93])], 'partial'));
    await handlePrintfulOrderEvent(w.deps, event('shipment_sent'));

    expect(w.docs.order.fulfilmentStatus).toBe('partly_shipped');
    expect(w.docs['config/a']).toMatchObject({ fulfilmentStatus: 'shipped', trackingNumber: 'TRK1' });
    expect(w.docs['config/c']).toMatchObject({ fulfilmentStatus: 'shipped', trackingNumber: 'TRK1' });
    expect(w.docs['config/b']).toEqual({});
    expect(w.docs['cart/b']).toEqual({});
  });

  it('the second parcel completes the order: "shipped", with both parcels listed', async () => {
    const order = printfulOrder([parcel('TRK1', [91, 93])], 'partial');
    const w = world(order);
    await handlePrintfulOrderEvent(w.deps, event('shipment_sent'));
    order.shipments = [parcel('TRK1', [91, 93]), parcel('TRK2', [92])];
    order.status = 'fulfilled';
    await handlePrintfulOrderEvent(w.deps, event('shipment_sent'));

    expect(w.docs.order.fulfilmentStatus).toBe('shipped');
    expect((w.docs.order.shipments as Array<{ configIds: string[] }>).map((s) => s.configIds)).toEqual([
      ['a', 'c'],
      ['b'],
    ]);
    expect(w.docs['config/b']).toMatchObject({ fulfilmentStatus: 'shipped', trackingNumber: 'TRK2' });
    expect(w.docs['config/a']).toMatchObject({ trackingNumber: 'TRK1' });
  });

  it('a repeated event for a partly shipped order is recognised', async () => {
    const w = world(printfulOrder([parcel('TRK1', [91])], 'partial'));
    await handlePrintfulOrderEvent(w.deps, event('shipment_sent'));
    expect(await handlePrintfulOrderEvent(w.deps, event('shipment_sent'))).toBe('already');
  });
});

describe('shipment_delivered', () => {
  it('every parcel delivered: the order is delivered', async () => {
    const w = world(printfulOrder([parcel('TRK1', [91, 92, 93], { status: 'delivered' })]));
    await handlePrintfulOrderEvent(w.deps, event('shipment_delivered'));
    expect(w.docs.order).toMatchObject({ fulfilmentStatus: 'delivered', deliveredAt: 'NOW' });
    for (const id of ['a', 'b', 'c']) expect(w.docs[`config/${id}`].fulfilmentStatus).toBe('delivered');
  });

  it('one parcel of two delivered: its designs are delivered, the order is still shipped', async () => {
    const w = world(
      printfulOrder([parcel('TRK1', [91, 93]), parcel('TRK2', [92], { status: 'delivered' })]),
    );
    await handlePrintfulOrderEvent(w.deps, event('shipment_delivered'));
    expect(w.docs.order.fulfilmentStatus).toBe('shipped');
    expect(w.docs.order).not.toHaveProperty('deliveredAt');
    expect(w.docs['config/b']).toMatchObject({ fulfilmentStatus: 'delivered', trackingNumber: 'TRK2' });
    expect(w.docs['config/a']).toEqual({});
  });
});

describe('order-level events', () => {
  it('order_failed marks every config, cart item and the order doc', async () => {
    const w = world(printfulOrder([], 'failed'));
    expect(await handlePrintfulOrderEvent(w.deps, event('order_failed', { reason: 'Bad file' }))).toBe('recorded');
    for (const id of ['a', 'b', 'c']) {
      expect(w.docs[`config/${id}`]).toMatchObject({ fulfilmentStatus: 'failed', fulfilmentReason: 'Bad file' });
      expect(w.docs[`cart/${id}`]).toMatchObject({ fulfilmentStatus: 'failed' });
    }
    expect(w.docs.order).toMatchObject({ fulfilmentStatus: 'failed', fulfilmentReason: 'Bad file', updatedAt: 'NOW' });
    expect(w.alerts).toHaveLength(1);
  });
});

describe('a legacy single-design order', () => {
  it('a one-item merch_orders doc behaves exactly like the single config did', async () => {
    const legacy: MerchOrderDoc = { uid: 'u1', configIds: ['solo'] };
    const fields = {
      fulfilmentStatus: 'shipped',
      printfulOrderStatus: 'fulfilled',
      fulfilmentUpdatedAt: 'NOW',
      carrier: 'LPS',
      trackingNumber: 'LV1',
      trackingUrl: 'https://t/LV1',
      shippedAt: 'NOW',
    };
    const w = planFulfilmentWrites(legacy, fields, printfulOrder([parcel('LV1')]), (ms) => ms, 'NOW');
    expect(w.configFields).toEqual({ solo: fields });
    expect(w.orderFields.fulfilmentStatus).toBe('shipped');
  });
});

describe('helpers', () => {
  it('shipmentConfigIds ignores unknown item ids and falls back to every design', () => {
    expect(shipmentConfigIds(parcel('X', [92, 999]), doc)).toEqual(['b']);
    expect(shipmentConfigIds(parcel('X', [999]), doc)).toEqual(['a', 'b', 'c']);
    expect(shipmentConfigIds(parcel('X', [91]), { uid: 'u', configIds: ['a', 'b'] })).toEqual(['a', 'b']);
  });

  it('shipmentMillis reads unix seconds, milliseconds and dates', () => {
    expect(shipmentMillis(1765670400)).toBe(1765670400000);
    expect(shipmentMillis(1765670400000)).toBe(1765670400000);
    expect(shipmentMillis('2026-12-14T00:00:00Z')).toBe(Date.parse('2026-12-14T00:00:00Z'));
    expect(shipmentMillis(null)).toBeNull();
    expect(shipmentMillis('nonsense')).toBeNull();
  });
});
