// What a Printful order contains (M234).
//
// The order is built from the MerchConfig — the tee's variant, quantity and
// print files — and NEVER from the Shopify order's line items, so add-on lines
// such as the mark-free upgrade (a $5 checkout line with no physical product)
// can never become a Printful item.

export type PrintfulFile = { type: string; url: string };
export type PrintfulItem = { variant_id: number; quantity: number; files: PrintfulFile[] };

/**
 * The tee's files, in Printful v1 file types. The Roavvy mark's outside
 * back-neck label (`label_outside`) is sent only when there is no back file:
 * Printful refuses it alongside a back print, and on a printed back the mark
 * is already drawn into the back file.
 */
export function printfulOrderFiles(
  frontUrl: string | null,
  backUrl: string | null,
  labelOutsideUrl: string | null,
  // M252: the tank's mark label prints inside (it has no outside label).
  labelType: 'label_outside' | 'label_inside' = 'label_outside',
): PrintfulFile[] {
  const files: PrintfulFile[] = [];
  if (frontUrl) files.push({ type: 'front', url: frontUrl });
  if (backUrl) files.push({ type: 'back', url: backUrl });
  if (labelOutsideUrl && !backUrl) files.push({ type: labelType, url: labelOutsideUrl });
  return files;
}

/** Exactly one item: the tee. Add-on lines are never Printful items. */
export function printfulOrderItems(
  printfulVariantId: number,
  quantity: number,
  files: PrintfulFile[],
): PrintfulItem[] {
  return [{ variant_id: printfulVariantId, quantity, files }];
}

// ── Printful v2 orders (M219, ADR-186 decision 4) ───────────────────────────
//
// The v2 order is built from the SAME PrintfulFile list as the v1 order, so
// both APIs always receive the same files on the same placements: a v1 file
// type is the v2 placement name ('front', 'back', 'label_outside',
// 'label_inside'). Verified by the M215 probe (scripts/printful/v2-probe.mjs):
// v2 keeps every placement and file, and prices them as v1 does.

/** Which Printful Orders API creates the order (server flag PRINTFUL_ORDERS_V2). */
export type PrintfulOrdersApi = 'v1' | 'v2';

export type PrintfulV2Layer = { type: 'file'; url: string };
export type PrintfulV2Placement = { placement: string; technique: 'dtg'; layers: PrintfulV2Layer[] };
export type PrintfulV2Item = {
  source: 'catalog';
  catalog_variant_id: number;
  quantity: number;
  placements: PrintfulV2Placement[];
};

/** The v2 placement for a v1 file type (v1 calls the front file 'default'). */
export function v2PlacementName(fileType: string): string {
  return fileType === 'default' ? 'front' : fileType;
}

/** The v1 files as v2 placements: one DTG placement per file, in the same order. */
export function printfulV2Placements(files: PrintfulFile[]): PrintfulV2Placement[] {
  return files.map((f) => ({
    placement: v2PlacementName(f.type),
    technique: 'dtg',
    layers: [{ type: 'file', url: f.url }],
  }));
}

/**
 * Exactly one v2 item: the tee. Printful's v1 `variant_id` is the v2
 * `catalog_variant_id` (the same catalogue; checked by the M215 probe).
 */
export function printfulV2OrderItems(
  printfulVariantId: number,
  quantity: number,
  files: PrintfulFile[],
): PrintfulV2Item[] {
  return [
    {
      source: 'catalog',
      catalog_variant_id: printfulVariantId,
      quantity,
      placements: printfulV2Placements(files),
    },
  ];
}

/** Printful refuses a packing-slip `custom_order_id` longer than this. */
export const PACKING_SLIP_ID_MAX = 20;

/**
 * The order id printed on the packing slip. The Shopify order number (#1007)
 * is what the traveller sees in their receipt and is short; the Shopify order
 * id is the fallback. Prod Shopify order ids are 14 digits, so
 * `ROAVVY-<id>` was 21 characters and Printful rejected every prod order.
 */
export function packingSlipOrderId(
  orderNumber: number | undefined,
  shopifyOrderId: string,
): string {
  const ref = orderNumber !== undefined ? String(orderNumber) : shopifyOrderId;
  const id = `ROAVVY-${ref}`;
  return id.length <= PACKING_SLIP_ID_MAX ? id : ref.slice(-PACKING_SLIP_ID_MAX);
}

// ── Shopify-sync duplicate (M250) ─────────────────────────────────────────────
//
// The prod Printful store is connected to Shopify, so Printful's own Shopify
// integration can import every Shopify order as a second Printful order. That
// copy is built from the synced product's static artwork, not the traveller's
// design. The tee's sync variants are marked "ignored" in Printful so it is not
// imported; this is the safety net if one is imported anyway (a new variant,
// the flag reset): after our API order is created, a cancellable copy keyed by
// the Shopify order number is cancelled.

export type PrintfulOrderSummary = {
  id: number;
  status: string;
  items?: Array<{ sync_variant_id?: number | null }>;
};

/** Printful order states that can still be cancelled with no production cost. */
export const CANCELLABLE_PRINTFUL_STATUSES = new Set(['draft', 'pending', 'failed', 'onhold', 'inreview']);

/**
 * True when [order] is Printful's Shopify-sync copy of the order we just made:
 * not our own order, made from synced (store) variants, and still cancellable.
 */
export function isShopifySyncDuplicate(order: PrintfulOrderSummary, ourOrderId: number | null): boolean {
  if (ourOrderId !== null && order.id === ourOrderId) return false;
  if (!CANCELLABLE_PRINTFUL_STATUSES.has(order.status)) return false;
  const items = order.items ?? [];
  return items.length > 0 && items.every((i) => !!i.sync_variant_id);
}

export type DuplicateOutcome = 'none' | 'cancelled' | 'kept' | 'error';

/**
 * Looks up the Printful order Printful's Shopify integration would create for
 * Shopify order number [orderNumber] (its external_id) and cancels it when it
 * is a cancellable sync duplicate. Never throws.
 */
export async function cancelShopifySyncDuplicate(
  fetchFn: typeof fetch,
  apiKey: string,
  orderNumber: string,
  ourOrderId: number | null,
): Promise<DuplicateOutcome> {
  try {
    const headers = { Authorization: `Bearer ${apiKey}` };
    const res = await fetchFn(
      `https://api.printful.com/orders/@${encodeURIComponent(orderNumber)}`,
      { headers },
    );
    if (res.status === 404) return 'none';
    if (!res.ok) return 'error';
    const order = ((await res.json()) as { result?: PrintfulOrderSummary }).result;
    if (!order) return 'none';
    if (!isShopifySyncDuplicate(order, ourOrderId)) return 'kept';
    const del = await fetchFn(`https://api.printful.com/orders/${order.id}`, {
      method: 'DELETE',
      headers,
    });
    return del.ok ? 'cancelled' : 'error';
  } catch {
    return 'error';
  }
}
