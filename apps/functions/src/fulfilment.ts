// Printful order events → Shopify fulfilment and order status (M273).
//
// Roavvy creates Printful orders itself (shopifyOrderCreated); Printful's
// Shopify sync is off (M250). So when Printful ships a parcel nothing tells
// Shopify: this module does, and records the state for the app.
//
// Printful's webhooks are unsigned, so an event is only a hint: the order is
// always re-read from the Printful API (with our store's key) and only what
// that returns is acted on.

import type { AdminGraphql } from './shopifyAdmin';

// ── Types ─────────────────────────────────────────────────────────────────────

/** Printful v2 event types this module handles. */
export const PRINTFUL_ORDER_EVENTS = [
  'shipment_sent',
  'shipment_delivered',
  'shipment_returned',
  'order_failed',
  'order_canceled',
  'order_put_hold',
  'order_remove_hold',
] as const;
export type PrintfulOrderEvent = (typeof PRINTFUL_ORDER_EVENTS)[number];

/** What the app shows for an order (MerchConfig + cart item `fulfilmentStatus`). */
export type FulfilmentStatus =
  | 'in_production'
  | 'shipped'
  | 'delivered'
  | 'returned'
  | 'failed'
  | 'on_hold'
  | 'canceled'
  // M276: some items of a multi-design order have shipped, not all yet
  // (only ever on the merch_orders doc, never on one design).
  | 'partly_shipped';

/** A Printful v1 order as re-read from `GET /orders/{id}` (fields used here). */
export type PrintfulOrder = {
  id: number;
  external_id: string | null;
  status: string;
  shipments?: Array<{
    id?: number;
    carrier?: string | null;
    service?: string | null;
    tracking_number?: string | null;
    tracking_url?: string | null;
    status?: string | null;
    shipped_at?: number | string | null;
    delivered_at?: number | string | null;
    /** M276: the order items in this parcel (`item_id` = an order item's id). */
    items?: Array<{ item_id?: number; quantity?: number }> | null;
  }>;
};

export type Tracking = { number: string; url: string | null; company: string | null };

export type OrderRecord = {
  /** Current `fulfilmentStatus` and tracking number, for idempotency. */
  fulfilmentStatus?: string | null;
  trackingNumber?: string | null;
};

export type FulfilmentDeps = {
  /** Re-reads the order from Printful; null when our store has no such order. */
  getPrintfulOrder(printfulOrderId: number): Promise<PrintfulOrder | null>;
  /** The MerchConfig for a Shopify order id; null for a non-Roavvy order. */
  findOrder(shopifyOrderId: string): Promise<OrderRecord | null>;
  /**
   * Writes fields to the order: its merch_orders doc, every MerchConfig and
   * their cart items (M276). [order] is the re-read Printful order, so a
   * shipment's tracking is recorded only on the designs in that parcel.
   */
  updateOrder(shopifyOrderId: string, fields: Record<string, unknown>, order: PrintfulOrder): Promise<void>;
  /** Shopify Admin GraphQL; created lazily (only shipments need it). */
  shopify(): Promise<AdminGraphql>;
  now(): unknown;
  log(msg: string): void;
  /** Alert-worthy problems: logged with the `[M273_ALERT]` tag. */
  alert(msg: string): void;
};

export type EventOutcome =
  | 'ignored'
  | 'unknown_order'
  | 'not_roavvy'
  | 'mismatch'
  | 'no_tracking'
  | 'already'
  | 'fulfilled'
  | 'recorded';

// ── Event parsing ─────────────────────────────────────────────────────────────

/** The event type and Printful order id from a webhook body, or null. */
export function parsePrintfulEvent(
  body: unknown,
): { type: PrintfulOrderEvent; printfulOrderId: number; reason: string | null } | null {
  if (!body || typeof body !== 'object') return null;
  const b = body as { type?: unknown; data?: { order?: { id?: unknown }; reason?: unknown } };
  if (typeof b.type !== 'string' || !(PRINTFUL_ORDER_EVENTS as readonly string[]).includes(b.type)) {
    return null;
  }
  const id = Number(b.data?.order?.id);
  if (!Number.isInteger(id) || id <= 0) return null;
  const reason = typeof b.data?.reason === 'string' ? b.data.reason.slice(0, 300) : null;
  return { type: b.type as PrintfulOrderEvent, printfulOrderId: id, reason };
}

/** The tracking of the order's latest shipment that has a tracking number. */
export function latestTracking(order: PrintfulOrder): Tracking | null {
  const withTracking = (order.shipments ?? []).filter((s) => !!s.tracking_number);
  const s = withTracking[withTracking.length - 1];
  if (!s?.tracking_number) return null;
  return {
    number: s.tracking_number,
    url: s.tracking_url ?? null,
    company: s.carrier ?? null,
  };
}

// ── Shopify ───────────────────────────────────────────────────────────────────

const FULFILLMENT_ORDERS_QUERY = `
query RoavvyFulfillmentOrders($id: ID!) {
  order(id: $id) {
    id
    name
    fulfillmentOrders(first: 20) {
      nodes { id status }
    }
  }
}`;

const FULFILLMENT_CREATE = `
mutation RoavvyFulfil($fulfillment: FulfillmentInput!) {
  fulfillmentCreate(fulfillment: $fulfillment) {
    fulfillment { id status }
    userErrors { field message }
  }
}`;

/** Fulfillment orders Shopify will still fulfil. */
const FULFILLABLE = new Set(['OPEN', 'IN_PROGRESS']);

/**
 * Fulfils every open fulfillment order of a Shopify order with [tracking] and
 * asks Shopify to email the customer. Every line goes in one fulfilment: the
 * tee and, when present, the mark-free add-on line (nothing physical, but it
 * must not leave the order "partially fulfilled").
 *
 * Returns 'already' when nothing is left to fulfil (a repeat delivery).
 */
export async function fulfilShopifyOrder(
  gql: AdminGraphql,
  shopifyOrderId: string,
  tracking: Tracking,
): Promise<'fulfilled' | 'already' | 'not_found'> {
  const data = await gql<{
    order: { id: string; name: string; fulfillmentOrders: { nodes: Array<{ id: string; status: string }> } } | null;
  }>(FULFILLMENT_ORDERS_QUERY, { id: `gid://shopify/Order/${shopifyOrderId}` });
  if (!data.order) return 'not_found';

  const open = data.order.fulfillmentOrders.nodes.filter((fo) => FULFILLABLE.has(fo.status));
  if (open.length === 0) return 'already';

  const result = await gql<{
    fulfillmentCreate: { fulfillment: { id: string } | null; userErrors: Array<{ field?: string[]; message: string }> };
  }>(FULFILLMENT_CREATE, {
    fulfillment: {
      lineItemsByFulfillmentOrder: open.map((fo) => ({ fulfillmentOrderId: fo.id })),
      notifyCustomer: true,
      trackingInfo: {
        number: tracking.number,
        ...(tracking.url ? { url: tracking.url } : {}),
        ...(tracking.company ? { company: tracking.company } : {}),
      },
    },
  });
  const errors = result.fulfillmentCreate.userErrors;
  if (errors.length > 0 || !result.fulfillmentCreate.fulfillment) {
    throw new Error(`fulfillmentCreate refused: ${JSON.stringify(errors)}`);
  }
  return 'fulfilled';
}

// ── Event handling ────────────────────────────────────────────────────────────

/** Printful v1 order statuses that confirm each order-level event. */
const CONFIRMING_STATUS: Partial<Record<PrintfulOrderEvent, string[]>> = {
  order_failed: ['failed'],
  order_canceled: ['canceled'],
  order_put_hold: ['onhold'],
  order_remove_hold: ['pending', 'inprocess', 'partial', 'draft'],
};

const STATUS_FOR: Record<PrintfulOrderEvent, FulfilmentStatus> = {
  shipment_sent: 'shipped',
  shipment_delivered: 'delivered',
  shipment_returned: 'returned',
  order_failed: 'failed',
  order_canceled: 'canceled',
  order_put_hold: 'on_hold',
  order_remove_hold: 'in_production',
};

/** Handles one Printful webhook body. Never throws for bad input. */
export async function handlePrintfulOrderEvent(
  deps: FulfilmentDeps,
  body: unknown,
): Promise<EventOutcome> {
  const event = parsePrintfulEvent(body);
  if (!event) return 'ignored';

  // Never trust the payload: re-read the order with our own store's key.
  const order = await deps.getPrintfulOrder(event.printfulOrderId);
  if (!order) {
    deps.log(`[printfulOrderWebhook] ${event.type}: order ${event.printfulOrderId} not in our store`);
    return 'unknown_order';
  }
  const shopifyOrderId = order.external_id;
  const record = shopifyOrderId ? await deps.findOrder(shopifyOrderId) : null;
  if (!shopifyOrderId || !record) {
    deps.log(`[printfulOrderWebhook] ${event.type}: Printful ${order.id} is not a Roavvy order`);
    return 'not_roavvy';
  }

  const confirming = CONFIRMING_STATUS[event.type];
  if (confirming && !confirming.includes(order.status)) {
    deps.log(
      `[printfulOrderWebhook] ${event.type} for ${order.id} but Printful says status=${order.status}; ignored`,
    );
    return 'mismatch';
  }

  const status = STATUS_FOR[event.type];
  const base = {
    fulfilmentStatus: status,
    printfulOrderStatus: order.status,
    fulfilmentUpdatedAt: deps.now(),
  };

  if (event.type === 'shipment_sent' || event.type === 'shipment_delivered') {
    const tracking = latestTracking(order);
    if (!tracking) {
      deps.alert(`${event.type} for Printful ${order.id} (Shopify ${shopifyOrderId}) has no tracking number`);
      return 'no_tracking';
    }
    const trackingFields = {
      carrier: tracking.company,
      trackingNumber: tracking.number,
      trackingUrl: tracking.url,
    };

    if (event.type === 'shipment_delivered') {
      await deps.updateOrder(shopifyOrderId, { ...base, ...trackingFields, deliveredAt: deps.now() }, order);
      return 'recorded';
    }

    const alreadyShipped =
      (record.fulfilmentStatus === 'shipped' ||
        record.fulfilmentStatus === 'partly_shipped' ||
        record.fulfilmentStatus === 'delivered') &&
      record.trackingNumber === tracking.number;
    if (alreadyShipped) return 'already';

    const gql = await deps.shopify();
    const outcome = await fulfilShopifyOrder(gql, shopifyOrderId, tracking);
    if (outcome === 'not_found') {
      deps.alert(`Shopify order ${shopifyOrderId} not found while fulfilling Printful ${order.id}`);
    }
    await deps.updateOrder(shopifyOrderId, { ...base, ...trackingFields, shippedAt: deps.now() }, order);
    deps.log(
      `[printfulOrderWebhook] Shopify ${shopifyOrderId} ${outcome} with ${tracking.company ?? '?'} ${tracking.number}`,
    );
    return outcome === 'fulfilled' ? 'fulfilled' : 'already';
  }

  // Order-level problems and hold changes: record, alert, never act on money.
  await deps.updateOrder(shopifyOrderId, { ...base, fulfilmentReason: event.reason }, order);
  if (status !== 'in_production') {
    deps.alert(
      `Printful ${order.id} (Shopify ${shopifyOrderId}) is ${status}${event.reason ? `: ${event.reason}` : ''}`,
    );
  }
  return 'recorded';
}
