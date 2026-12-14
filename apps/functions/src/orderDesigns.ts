// Which designs a Shopify order holds (M275, ADR-190).
//
// Two order shapes reach shopifyOrderCreated:
//  1. Multi (createCartCheckout, M274): each design's line carries the line
//     property `_merchConfigId`. A mark-free add-on line carries the same
//     property but is not a garment, so it never sets the quantity.
//  2. Legacy (1.1.x apps, createMerchCart): one design, named by the
//     cart-level note attribute `merchConfigId`. Its quantity comes from the
//     merch_config, exactly as before.
//
// A line without the property is ignored (it is not a Roavvy design).

import { CART_SESSION_ATTRIBUTE, LINE_CONFIG_ATTRIBUTE } from './cartCheckout';

export type ShopifyNameValue = { name?: string; value?: unknown };

/** The parts of a Shopify orders/create payload read here. */
export type ShopifyOrderLines = {
  note_attributes?: ShopifyNameValue[] | null;
  line_items?: Array<{
    variant_id?: number | string | null;
    quantity?: number | null;
    properties?: ShopifyNameValue[] | null;
  }> | null;
};

export type OrderDesign = {
  configId: string;
  /** The paid garment quantity; null means "use the merch_config's". */
  quantity: number | null;
};

export type OrderDesigns =
  | { shape: 'multi'; designs: OrderDesign[]; sessionId: string | null }
  | { shape: 'legacy'; designs: [OrderDesign]; sessionId: null }
  | { shape: 'none'; designs: []; sessionId: null };

function valueOf(list: ShopifyNameValue[] | null | undefined, name: string): string | null {
  const hit = (list ?? []).find((a) => a?.name === name);
  const v = hit?.value;
  return typeof v === 'string' && v.length > 0 ? v : typeof v === 'number' ? String(v) : null;
}

/** The numeric id at the end of a Shopify GID (or the id itself). */
export function numericShopifyId(gidOrId: string | number | null | undefined): string | null {
  if (gidOrId === null || gidOrId === undefined) return null;
  const m = String(gidOrId).match(/(\d+)$/);
  return m ? m[1] : null;
}

/**
 * The designs in [order], in the order their lines appear.
 *
 * [markFreeVariantGid] identifies the add-on line; when it is unknown, a
 * design's quantity is the largest of its lines (the add-on always has the
 * garment's quantity).
 */
export function parseOrderDesigns(
  order: ShopifyOrderLines,
  markFreeVariantGid: string | null,
): OrderDesigns {
  const addOnId = numericShopifyId(markFreeVariantGid);
  const byConfig = new Map<string, { garment: number; any: number }>();
  for (const line of order.line_items ?? []) {
    const configId = valueOf(line?.properties, LINE_CONFIG_ATTRIBUTE);
    if (!configId) continue;
    const qty = typeof line.quantity === 'number' && line.quantity > 0 ? line.quantity : 0;
    const isAddOn = addOnId !== null && numericShopifyId(line.variant_id) === addOnId;
    const entry = byConfig.get(configId) ?? { garment: 0, any: 0 };
    if (!isAddOn) entry.garment += qty;
    entry.any = Math.max(entry.any, qty);
    byConfig.set(configId, entry);
  }

  if (byConfig.size > 0) {
    const designs = [...byConfig.entries()].map(([configId, q]) => {
      const counted = addOnId !== null ? q.garment : q.any;
      const quantity = counted > 0 ? counted : null;
      return { configId, quantity };
    });
    return {
      shape: 'multi',
      designs,
      sessionId: valueOf(order.note_attributes, CART_SESSION_ATTRIBUTE),
    };
  }

  const legacy = valueOf(order.note_attributes, 'merchConfigId');
  if (legacy) return { shape: 'legacy', designs: [{ configId: legacy, quantity: null }], sessionId: null };
  return { shape: 'none', designs: [], sessionId: null };
}
