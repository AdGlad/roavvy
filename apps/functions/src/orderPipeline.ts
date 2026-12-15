// A paid Shopify order becomes ONE Printful order (M275, ADR-190).
//
// shopifyOrderCreated hands the webhook body to handleShopifyOrder. The
// designs come from parseOrderDesigns: the line property `_merchConfigId`
// (createCartCheckout, many designs) or the legacy cart attribute
// `merchConfigId` (1.1.x apps, one design). Either way the order is sent to
// Printful as one order with one item per design, so Printful ships the items
// together and bills first-item-plus-additional-item shipping.
//
// For a legacy order the Printful request is exactly the one sent before
// M275 (see the regression test in __tests__/orderPipeline).
//
// Records written:
//  - merch_orders/{shopifyOrderId}: the order, its items and its status
//    (ordered → submitted | partial | failed);
//  - every merch_config: status 'ordered', shopifyOrderId, orderGroupId and,
//    once Printful accepts it, printfulOrderId;
//  - every cart item made from those configs: status 'purchased';
//  - the checkout session (multi orders): paid → submitted | partial | failed.
//
// Nothing is refunded automatically. Problems are logged with [M273_ALERT].

import { parseOrderDesigns } from './orderDesigns';
import {
  PrintfulFile,
  PrintfulItem,
  PrintfulOrdersApi,
  PrintfulV2Item,
  packingSlipOrderId,
  printfulOrderFiles,
  printfulOrderItems,
  printfulV2OrderItems,
} from './printfulOrder';

// ── Types ─────────────────────────────────────────────────────────────────────

/** The merch_config fields the pipeline reads. */
export type OrderConfig = {
  configId: string;
  userId?: string;
  variantId: string;
  quantity: number;
  printfulOrderId?: string | null;
  shopifyOrderId?: string | null;
  giftSubject?: string | null;
  giftMessage?: string | null;
};

/** A merch_config found for an order, with the owner's uid. */
export type FoundConfig = {
  uid: string;
  config: OrderConfig;
  /** Opaque to the pipeline (the Firestore reference in production). */
  handle?: unknown;
};

/** Freshly signed print file URLs for one design. */
export type PrintFiles = { front: string | null; back: string | null; label: string | null };

export type ShopifyAddress = {
  name?: string;
  address1?: string;
  address2?: string;
  city?: string;
  province_code?: string;
  zip?: string;
  country_code?: string;
  phone?: string;
};

/** The parts of the Shopify orders/create payload used here. */
export type ShopifyOrderPayload = {
  id?: number | string;
  name?: string;
  order_number?: number;
  test?: boolean;
  currency?: string;
  total_price?: string;
  total_price_set?: { presentment_money?: { amount?: string; currency_code?: string } };
  note_attributes?: Array<{ name?: string; value?: unknown }> | null;
  line_items?: Array<{
    variant_id?: number | string | null;
    quantity?: number | null;
    properties?: Array<{ name?: string; value?: unknown }> | null;
  }> | null;
  shipping_address?: ShopifyAddress | null;
};

export type PrintfulCreateResponse = {
  code?: number;
  result?: { id?: number; status?: string; items?: Array<{ id?: number }> };
  error?: { reason?: string; message?: string; api_error_code?: string };
};

export type OrderPipelineDeps = {
  /** The mark-free add-on's variant GID in this store (to read quantities). */
  markFreeVariantGid: string | null;
  /** The merch_config with this configId, in any user's collection. */
  findConfig(configId: string): Promise<FoundConfig | null>;
  sessionExists(uid: string, sessionId: string): Promise<boolean>;
  updateSession(uid: string, sessionId: string, fields: Record<string, unknown>): Promise<void>;
  /** merch_orders/{shopifyOrderId}, or null. */
  getOrder(shopifyOrderId: string): Promise<Record<string, unknown> | null>;
  /** Merges [fields] into merch_orders/{shopifyOrderId}. */
  writeOrder(shopifyOrderId: string, fields: Record<string, unknown>): Promise<void>;
  /**
   * Claims the order for this webhook delivery, atomically. False when the
   * order already went to Printful, or another delivery claimed it recently
   * (Shopify can deliver the same webhook twice at the same moment).
   */
  claimOrder(shopifyOrderId: string): Promise<boolean>;
  /** Printful's id for the order with this external id, or null. */
  findPrintfulOrderId(externalId: string): Promise<string | null>;
  updateConfig(found: FoundConfig, fields: Record<string, unknown>): Promise<void>;
  /** Marks the config's cart items purchased; never throws. */
  markCartItemsPurchased(found: FoundConfig, shopifyOrderId: string): Promise<number>;
  /** Links the config's ArtworkConfirmation (M48); never throws. */
  linkArtwork(found: FoundConfig, shopifyOrderId: string): Promise<void>;
  /**
   * Fresh print file URLs, regenerating a missing file where possible. Null
   * when the design has no usable file; throws on a transient failure (the
   * webhook then answers 500 and Shopify retries).
   */
  printFiles(found: FoundConfig, shopifyOrderId: string): Promise<PrintFiles | null>;
  printfulVariantId(variantId: string): number | null;
  /** Which Printful label carries the Roavvy mark for this garment (M259). */
  labelType(variantId: string): 'label_outside' | 'label_inside';
  printfulApiKey: string;
  logoUrl: string;
  /** M219: which Printful Orders API creates the order (PRINTFUL_ORDERS_V2). */
  printfulApi: PrintfulOrdersApi;
  /**
   * Sends the order to Printful with [api] (draft for test orders and outside
   * prod). A v2 answer is normalised to the v1 shape (printfulV2.ts);
   * `confirmError` is set when a v2 order that had to be confirmed was
   * created but could not be confirmed.
   */
  submitPrintfulOrder(
    isTest: boolean,
    body: Record<string, unknown>,
    api: PrintfulOrdersApi,
  ): Promise<{ ok: boolean; status: number; data: PrintfulCreateResponse; confirmError?: string }>;
  /** M250: cancels Printful's Shopify-sync copy of the order, if any. */
  cancelDuplicate(orderNumber: string, printfulOrderId: number | null): Promise<string>;
  now(): unknown;
  log(msg: string): void;
  /** Alert-worthy problems: logged with the `[M273_ALERT]` tag. */
  alert(msg: string): void;
};

export type OrderOutcome =
  | 'ignored'
  | 'not_roavvy'
  | 'not_found'
  | 'already'
  | 'failed'
  | 'submitted'
  | 'partial';

// ── Printful payload ──────────────────────────────────────────────────────────

export const PACKING_SLIP_MESSAGE = 'Thank you for your Roavvy order! Made with your travel memories. 🌍';

/** The Printful recipient from the Shopify shipping address. */
export function printfulRecipient(addr: ShopifyAddress | null | undefined): Record<string, string> {
  return addr
    ? {
        name: addr.name ?? '',
        address1: addr.address1 ?? '',
        address2: addr.address2 ?? '',
        city: addr.city ?? '',
        state_code: addr.province_code ?? '',
        zip: addr.zip ?? '',
        country_code: addr.country_code ?? '',
        phone: addr.phone ?? '',
      }
    : {};
}

/** One design as it goes to Printful. */
export type PrintfulDesign = {
  printfulVariantId: number;
  quantity: number;
  files: PrintfulFile[];
};

/**
 * The Printful v1 order body: one item per design, with its own files and
 * quantity. Add-on lines (the mark-free upgrade) are never items, because the
 * items come from the designs, never from the Shopify line items. The key
 * order matches the single-design body sent before M275.
 */
export function buildPrintfulOrderBody(args: {
  shopifyOrderId: string;
  orderNumber: number | undefined;
  recipient: Record<string, string>;
  designs: PrintfulDesign[];
  logoUrl: string;
  gift: { subject: string; message: string } | null;
}): Record<string, unknown> {
  const items: PrintfulItem[] = args.designs.flatMap((d) =>
    printfulOrderItems(d.printfulVariantId, d.quantity, d.files),
  );
  return {
    external_id: args.shopifyOrderId,
    recipient: args.recipient,
    items,
    // M79: Roavvy-branded packing slip on every order.
    packing_slip: {
      ...(args.logoUrl ? { logo_url: args.logoUrl } : {}),
      message: PACKING_SLIP_MESSAGE,
      email: 'support@roavvy.com',
      store_name: 'Roavvy',
      custom_order_id: packingSlipOrderId(args.orderNumber, args.shopifyOrderId),
    },
    // M81: the gift message, when the traveller marked the order as a gift.
    ...(args.gift ? { gift: args.gift } : {}),
  };
}

/**
 * The Printful v2 order body (M219): the same order as buildPrintfulOrderBody
 * — same external id, recipient, designs, files, packing slip and gift — in
 * v2's shape. Each item's placements are made from the design's v1 file list
 * (printfulV2Placements), so both APIs get identical files on identical
 * placements. The packing slip and gift move under `customization`.
 */
export function buildPrintfulOrderBodyV2(args: {
  shopifyOrderId: string;
  orderNumber: number | undefined;
  recipient: Record<string, string>;
  designs: PrintfulDesign[];
  logoUrl: string;
  gift: { subject: string; message: string } | null;
}): Record<string, unknown> {
  const v1 = buildPrintfulOrderBody(args);
  const orderItems: PrintfulV2Item[] = args.designs.flatMap((d) =>
    printfulV2OrderItems(d.printfulVariantId, d.quantity, d.files),
  );
  return {
    external_id: v1.external_id,
    recipient: v1.recipient,
    order_items: orderItems,
    customization: {
      packing_slip: v1.packing_slip,
      ...(args.gift ? { gift: args.gift } : {}),
    },
  };
}

/** The first design's gift note, cut to Printful's 200 characters. */
export function orderGift(configs: OrderConfig[]): { subject: string; message: string } | null {
  const c = configs.find((x) => x.giftSubject || x.giftMessage);
  if (!c) return null;
  return {
    subject: (c.giftSubject ?? '').slice(0, 200),
    message: (c.giftMessage ?? '').slice(0, 200),
  };
}

function orderTotal(p: ShopifyOrderPayload): { amount: string; currencyCode: string } | null {
  const pm = p.total_price_set?.presentment_money;
  if (pm?.amount && pm.currency_code) return { amount: pm.amount, currencyCode: pm.currency_code };
  if (p.total_price && p.currency) return { amount: p.total_price, currencyCode: p.currency };
  return null;
}

// ── The pipeline ──────────────────────────────────────────────────────────────

type Job = { found: FoundConfig; quantity: number };

/** Handles one Shopify orders/create body. */
export async function handleShopifyOrder(
  deps: OrderPipelineDeps,
  payload: ShopifyOrderPayload,
): Promise<OrderOutcome> {
  const shopifyOrderId = payload.id !== undefined && payload.id !== null ? String(payload.id) : null;
  if (!shopifyOrderId) return 'ignored';

  const parsed = parseOrderDesigns(payload, deps.markFreeVariantGid);
  if (parsed.shape === 'none') return 'not_roavvy';
  const legacy = parsed.shape === 'legacy';

  const existing = await deps.getOrder(shopifyOrderId);
  if (existing?.printfulOrderId) {
    deps.log(`[shopifyOrderCreated] already processed — printfulOrderId=${existing.printfulOrderId}`);
    return 'already';
  }

  if (!(await deps.claimOrder(shopifyOrderId))) {
    deps.log(`[shopifyOrderCreated] order ${shopifyOrderId}: another delivery is handling it`);
    return 'already';
  }

  const found = await Promise.all(parsed.designs.map((d) => deps.findConfig(d.configId)));

  if (legacy) {
    if (!found[0]) {
      deps.log(`[shopifyOrderCreated] No MerchConfig found for ${parsed.designs[0].configId}`);
      return 'not_found';
    }
    // Shopify sometimes delivers the same webhook twice.
    if (found[0].config.printfulOrderId) {
      deps.log(`[shopifyOrderCreated] already processed — printfulOrderId=${found[0].config.printfulOrderId}`);
      return 'already';
    }
  }

  parsed.designs.forEach((d, i) => {
    if (!found[i]) deps.alert(`Shopify order ${shopifyOrderId}: design ${d.configId} not found; not sent to Printful`);
  });

  // Every design must belong to one account: the checkout session's owner,
  // or else the first design's.
  const uids = [...new Set(found.filter((f): f is FoundConfig => !!f).map((f) => f.uid))];
  if (uids.length === 0) return 'not_found';
  let owner = uids[0];
  let sessionOwned = false;
  if (parsed.sessionId) {
    for (const uid of uids) {
      if (await deps.sessionExists(uid, parsed.sessionId)) {
        owner = uid;
        sessionOwned = true;
        break;
      }
    }
  }

  const jobs: Job[] = [];
  parsed.designs.forEach((d, i) => {
    const f = found[i];
    if (!f) return;
    if (f.uid !== owner) {
      deps.alert(
        `Shopify order ${shopifyOrderId}: design ${d.configId} belongs to another account; not sent to Printful`,
      );
      return;
    }
    if (!legacy && f.config.printfulOrderId) {
      if (f.config.shopifyOrderId !== shopifyOrderId) {
        deps.alert(
          `Shopify order ${shopifyOrderId}: design ${d.configId} was already ordered in Shopify order ` +
            `${f.config.shopifyOrderId ?? '?'}; not sent again (check for a refund)`,
        );
      }
      return;
    }
    jobs.push({ found: f, quantity: d.quantity ?? f.config.quantity });
  });
  if (jobs.length === 0) {
    deps.log(`[shopifyOrderCreated] order ${shopifyOrderId}: nothing left to send`);
    return 'already';
  }

  const now = deps.now();
  const items = jobs.map((j) => ({ configId: j.found.config.configId, quantity: j.quantity }));
  const configIds = items.map((i) => i.configId);
  const sessionId = sessionOwned ? parsed.sessionId : null;
  const updateSession = async (fields: Record<string, unknown>) => {
    if (sessionId) await deps.updateSession(owner, sessionId, { ...fields, updatedAt: deps.now() });
  };

  // ── The order is paid: record it ─────────────────────────────────────────
  for (const j of jobs) {
    await deps.updateConfig(j.found, { shopifyOrderId, status: 'ordered', orderGroupId: shopifyOrderId });
  }
  for (const j of jobs) {
    // The in-app cart item made from this config is now bought: the cart
    // hides it and the checkout screen shows its thank-you.
    const n = await deps.markCartItemsPurchased(j.found, shopifyOrderId);
    deps.log(`[shopifyOrderCreated] configId=${j.found.config.configId} cartItemsPurchased=${n}`);
  }
  for (const j of jobs) await deps.linkArtwork(j.found, shopifyOrderId);

  await deps.writeOrder(shopifyOrderId, {
    uid: owner,
    shopifyOrderId,
    orderName: payload.name ?? (payload.order_number !== undefined ? `#${payload.order_number}` : shopifyOrderId),
    items,
    configIds,
    status: 'ordered',
    shipments: (existing?.shipments as unknown[] | undefined) ?? [],
    totalPrice: orderTotal(payload),
    country: payload.shipping_address?.country_code ?? null,
    checkoutSessionId: sessionId,
    createdAt: existing?.createdAt ?? now,
    updatedAt: now,
  });
  await updateSession({ status: 'paid', shopifyOrderId });

  // ── Print files, per design ───────────────────────────────────────────────
  const failed: string[] = [];
  const ready: Array<{ job: Job; design: PrintfulDesign }> = [];
  const filesByJob: Array<PrintFiles | null> = [];
  for (const j of jobs) filesByJob.push(await deps.printFiles(j.found, shopifyOrderId));

  const failAll = async (configs: string[], why: string): Promise<OrderOutcome> => {
    for (const j of jobs) {
      if (configs.includes(j.found.config.configId)) {
        await deps.updateConfig(j.found, { designStatus: 'print_file_error' });
      }
    }
    await deps.writeOrder(shopifyOrderId, { status: 'failed', failedConfigIds: configIds, updatedAt: deps.now() });
    await updateSession({ status: 'failed', failedConfigIds: configIds });
    deps.alert(`Shopify order ${shopifyOrderId} not sent to Printful (${why}): ${configIds.join(', ')}`);
    return 'failed';
  };

  if (!deps.printfulApiKey) {
    deps.log('[shopifyOrderCreated] PRINTFUL_API_KEY not set');
    return failAll(configIds, 'no Printful key');
  }

  jobs.forEach((j, i) => {
    const c = j.found.config;
    const files = filesByJob[i];
    if (!files || (!files.front && !files.back)) {
      deps.log(`[shopifyOrderCreated] Failed to generate signed URLs for config ${c.configId}`);
      failed.push(c.configId);
      return;
    }
    const variant = deps.printfulVariantId(c.variantId);
    if (!variant) {
      deps.log(`[shopifyOrderCreated] No Printful variant ID for Shopify GID: ${c.variantId}`);
      failed.push(c.configId);
      return;
    }
    ready.push({
      job: j,
      design: {
        printfulVariantId: variant,
        quantity: j.quantity,
        // M234: label_outside only without a back file (printfulOrder.ts).
        files: printfulOrderFiles(files.front, files.back, files.label, deps.labelType(c.variantId)),
      },
    });
  });

  for (const j of jobs) {
    if (failed.includes(j.found.config.configId)) {
      await deps.updateConfig(j.found, { designStatus: 'print_file_error' });
    }
  }
  if (ready.length === 0) return failAll(configIds, 'no valid print files');

  // ── One Printful order ────────────────────────────────────────────────────
  const api: PrintfulOrdersApi = deps.printfulApi === 'v2' ? 'v2' : 'v1';
  const build = api === 'v2' ? buildPrintfulOrderBodyV2 : buildPrintfulOrderBody;
  const body = build({
    shopifyOrderId,
    orderNumber: payload.order_number,
    recipient: printfulRecipient(payload.shipping_address),
    designs: ready.map((r) => r.design),
    logoUrl: deps.logoUrl,
    gift: orderGift(ready.map((r) => r.job.found.config)),
  });
  const sentIds = ready.map((r) => r.job.found.config.configId);

  let printfulOrderId: string | null;
  let printfulItems: Array<{ itemId: number; configId: string }> = [];
  let confirmError: string | undefined;
  try {
    const sent = await deps.submitPrintfulOrder(payload.test === true, body, api);
    const { ok, status, data } = sent;
    confirmError = sent.confirmError;
    deps.log(
      `[shopifyOrderCreated] Printful ${api} API response for order ${shopifyOrderId}: status=${status} ${JSON.stringify(data)}`,
    );
    // OR-13: an order already exists for this external_id (a repeat webhook
    // that slipped past the guards above). Treated as success.
    const isAlreadyExists = data?.error?.api_error_code === 'OR-13';
    if (!isAlreadyExists && (!ok || data?.error || data?.code !== 200)) {
      return failAll(sentIds, `Printful refused the order`);
    }
    // On "already exists", ask Printful for the real id; never store a
    // placeholder (tracking webhooks look the order up by this id).
    printfulOrderId = isAlreadyExists
      ? ((existing?.printfulOrderId as string | undefined) ?? (await deps.findPrintfulOrderId(shopifyOrderId)))
      : String(data.result?.id);
    if (isAlreadyExists && !printfulOrderId) {
      deps.alert(`Shopify order ${shopifyOrderId}: Printful says it exists but its id could not be found`);
    }
    if (!isAlreadyExists) {
      // printfulOrderItems gives one item per design, in the order sent.
      const resultItems = data.result?.items ?? [];
      printfulItems = sentIds.flatMap((configId, i) => {
        const id = resultItems[i]?.id;
        return typeof id === 'number' ? [{ itemId: id, configId }] : [];
      });
    }
  } catch (err) {
    deps.log(`[shopifyOrderCreated] Printful request threw for order ${shopifyOrderId}: ${err}`);
    return failAll(sentIds, 'Printful request failed');
  }

  for (const r of ready) {
    await deps.updateConfig(r.job.found, {
      ...(printfulOrderId ? { printfulOrderId } : {}),
      designStatus: 'print_file_submitted',
    });
  }
  const outcome: OrderOutcome = failed.length > 0 ? 'partial' : 'submitted';
  await deps.writeOrder(shopifyOrderId, {
    ...(printfulOrderId ? { printfulOrderId } : {}),
    printfulItems,
    status: outcome,
    failedConfigIds: failed,
    // M219: recorded only for v2, so v1 writes stay exactly as before.
    ...(api === 'v2' ? { printfulApi: 'v2' } : {}),
    ...(confirmError ? { printfulConfirmError: confirmError } : {}),
    updatedAt: deps.now(),
  });
  if (confirmError) {
    deps.alert(
      `Shopify order ${shopifyOrderId}: Printful v2 order ${printfulOrderId ?? '?'} was created but NOT ` +
        `confirmed (${confirmError}); confirm it in Printful by hand`,
    );
  }
  await updateSession({ status: outcome, failedConfigIds: failed });
  if (failed.length > 0) {
    deps.alert(
      `partial order: Shopify order ${shopifyOrderId} sent to Printful ${printfulOrderId} without ` +
        `${failed.join(', ')} (print file problem; nothing refunded)`,
    );
  }

  // M250: cancel Printful's Shopify-sync copy of this order, if one was
  // imported (it carries the product's static art, not this design).
  if (payload.order_number !== undefined) {
    const dup = await deps.cancelDuplicate(String(payload.order_number), Number(printfulOrderId) || null);
    deps.log(`[shopifyOrderCreated] Shopify-sync duplicate for #${payload.order_number}: ${dup}`);
  }
  return outcome;
}
