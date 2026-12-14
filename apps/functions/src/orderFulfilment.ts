// Fulfilment updates for every design in an order (M276, ADR-190).
//
// One Shopify order is one Printful order, which may hold several designs
// (M275). handlePrintfulOrderEvent (fulfilment.ts) decides what an event
// means; this module decides where it is written:
//  - order-level events (failed, canceled, on hold, hold removed) go to the
//    merch_orders doc and to every design;
//  - a shipment goes to the designs in that parcel only. Printful can split
//    an order into several parcels (`shipment.items`). The order reads
//    "shipped" once every design is in a parcel, and "partly_shipped" before
//    that; its `shipments` list holds every parcel's tracking.
//
// Pure: index.ts applies the writes (the order doc, each merch_config and
// each config's cart items).

import type { PrintfulOrder } from './fulfilment';

/** The merch_orders fields read here. */
export type MerchOrderDoc = {
  uid: string;
  configIds: string[];
  /** Printful order item id → configId, saved when the order was created. */
  printfulItems?: Array<{ itemId: number; configId: string }>;
};

export type Shipment = {
  carrier: string | null;
  trackingNumber: string;
  trackingUrl: string | null;
  configIds: string[];
  shippedAt: unknown;
};

export type FulfilmentWrites = {
  /** Fields for merch_orders/{shopifyOrderId}. */
  orderFields: Record<string, unknown>;
  /** Fields per configId, for the merch_config and its cart items. */
  configFields: Record<string, Record<string, unknown>>;
};

/** The designs a Printful parcel holds; every design when it doesn't say. */
export function shipmentConfigIds(
  shipment: NonNullable<PrintfulOrder['shipments']>[number],
  doc: MerchOrderDoc,
): string[] {
  const byItem = new Map((doc.printfulItems ?? []).map((p) => [p.itemId, p.configId]));
  const ids = (shipment.items ?? [])
    .map((i) => (typeof i?.item_id === 'number' ? byItem.get(i.item_id) : undefined))
    .filter((id): id is string => !!id && doc.configIds.includes(id));
  return ids.length > 0 ? [...new Set(ids)] : [...doc.configIds];
}

/** Printful's shipment time (unix seconds or a date string) in milliseconds. */
export function shipmentMillis(v: number | string | null | undefined): number | null {
  if (typeof v === 'number' && Number.isFinite(v) && v > 0) return v < 1e12 ? v * 1000 : v;
  if (typeof v === 'string' && v.length > 0) {
    const n = Number(v);
    if (Number.isFinite(n) && n > 0) return n < 1e12 ? n * 1000 : n;
    const t = Date.parse(v);
    return Number.isNaN(t) ? null : t;
  }
  return null;
}

/**
 * Where [fields] (built by handlePrintfulOrderEvent) go, for the order
 * described by [doc]. [order] is the re-read Printful order; [toTime] turns
 * milliseconds into a stored time and [now] is used when Printful gives none.
 */
export function planFulfilmentWrites(
  doc: MerchOrderDoc,
  fields: Record<string, unknown>,
  order: PrintfulOrder,
  toTime: (millis: number) => unknown,
  now: unknown,
): FulfilmentWrites {
  const status = fields.fulfilmentStatus;
  const isShipment =
    (status === 'shipped' || status === 'delivered') && typeof fields.trackingNumber === 'string';

  if (!isShipment) {
    const configFields: Record<string, Record<string, unknown>> = {};
    for (const id of doc.configIds) configFields[id] = { ...fields };
    return { orderFields: { ...fields, updatedAt: now }, configFields };
  }

  const parcels = (order.shipments ?? []).filter((s) => !!s.tracking_number);
  const shipments: Shipment[] = parcels.map((s) => {
    const ms = shipmentMillis(s.shipped_at);
    return {
      carrier: s.carrier ?? null,
      trackingNumber: s.tracking_number as string,
      trackingUrl: s.tracking_url ?? null,
      configIds: shipmentConfigIds(s, doc),
      shippedAt: ms !== null ? toTime(ms) : now,
    };
  });

  // This event's parcel: the one with the tracking number being recorded.
  const thisParcel = shipments.filter((s) => s.trackingNumber === fields.trackingNumber);
  const inThisParcel = new Set(
    thisParcel.length > 0 ? thisParcel.flatMap((s) => s.configIds) : doc.configIds,
  );
  const configFields: Record<string, Record<string, unknown>> = {};
  for (const id of doc.configIds) if (inThisParcel.has(id)) configFields[id] = { ...fields };

  const shipped = new Set(shipments.flatMap((s) => s.configIds));
  for (const id of inThisParcel) shipped.add(id);
  const allShipped = doc.configIds.every((id) => shipped.has(id));
  const allDelivered =
    allShipped &&
    parcels.every(
      (p) =>
        p.status === 'delivered' ||
        shipmentMillis(p.delivered_at) !== null ||
        (status === 'delivered' && p.tracking_number === fields.trackingNumber),
    );

  let orderStatus: string;
  if (status === 'delivered' && allDelivered) orderStatus = 'delivered';
  else orderStatus = allShipped ? 'shipped' : 'partly_shipped';

  const orderFields: Record<string, unknown> = {
    ...fields,
    fulfilmentStatus: orderStatus,
    shipments,
    updatedAt: now,
  };
  if (orderStatus !== 'delivered') delete orderFields.deliveredAt;
  return { orderFields, configFields };
}
