// Printful v2 order creation (M219, ADR-186 decision 4).
//
// Behind the server flag PRINTFUL_ORDERS_V2 (env.ts); v1 stays the default
// and the fallback. The order body is built by buildPrintfulOrderBodyV2
// (orderPipeline.ts) from the same files as the v1 body.
//
// v2 always creates a DRAFT. An order is confirmed (sent to production) only
// when the v1 code would have confirmed it — prod, PRINTFUL_CONFIRM_ORDERS
// on, not a Shopify test order (printfulShouldConfirm in env.ts) — with
// POST /v2/orders/{id}/confirmation.
//
// The response is normalised to the v1 shape the pipeline already reads
// ({ code: 200, result: { id, status, items } }), and v2's "external_id must
// be unique" refusal to v1's OR-13, so idempotency works the same way.
//
// Facts proven by the M215 probe on the dev store (2026-12-15):
//  - v2 and v1 share order ids and item ids: GET /orders/{id} and
//    GET /orders/@{external_id} (v1) find v2-created orders, so
//    findPrintfulOrderId, the M250 duplicate check and the fulfilment
//    webhook (which re-reads with v1) need no change.
//  - Placements and costs are filled in asynchronously: right after the POST
//    the order reads with no placements and costs "calculating"; a few
//    seconds later every placement and file is there.

import type { PrintfulCreateResponse } from './orderPipeline';

export const PRINTFUL_V2_ORDERS_URL = 'https://api.printful.com/v2/orders';

type V2OrderData = {
  id?: number;
  status?: string;
  order_items?: Array<{ id?: number }>;
  costs?: { calculation_status?: string };
};

type V2Body = { data?: V2OrderData | string; error?: { reason?: string; message?: string } };

/** True when v2 refused the order because the external_id is already used. */
export function isV2DuplicateExternalId(status: number, json: unknown): boolean {
  if (status < 400 || status >= 500) return false;
  const b = (json ?? {}) as V2Body;
  const text = `${b.error?.message ?? ''} ${typeof b.data === 'string' ? b.data : ''}`;
  return /external[_ ]id/i.test(text) && /(unique|already used|already exists)/i.test(text);
}

/** A v2 POST /v2/orders answer in the v1 shape handleShopifyOrder reads. */
export function normalizeV2CreateResponse(status: number, json: unknown): PrintfulCreateResponse {
  const b = (json ?? {}) as V2Body;
  const d = typeof b.data === 'object' && b.data !== null ? b.data : undefined;
  if (status >= 200 && status < 300 && typeof d?.id === 'number') {
    return {
      code: 200,
      result: {
        id: d.id,
        status: d.status,
        items: (d.order_items ?? []).map((i) => ({ id: i.id })),
      },
    };
  }
  const message = b.error?.message ?? (typeof b.data === 'string' ? b.data : `HTTP ${status}`);
  return {
    code: status,
    error: {
      reason: b.error?.reason ?? 'Error',
      message,
      // The v1 code for "an order with this external_id exists".
      ...(isV2DuplicateExternalId(status, json) ? { api_error_code: 'OR-13' } : {}),
    },
  };
}

export type V2SubmitResult = {
  ok: boolean;
  status: number;
  data: PrintfulCreateResponse;
  /** Set when the order had to be confirmed and confirmation failed. */
  confirmError?: string;
};

export type V2SubmitOptions = {
  /** Wait between polls while Printful calculates costs (tests pass 0). */
  pollMs?: number;
  /** How many times to poll for the cost calculation before confirming. */
  pollTries?: number;
  log?: (msg: string) => void;
};

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

/**
 * True once Printful has processed every item's placements. Right after the
 * POST an item reads with no placements (and costs "calculating"); the
 * M215 probe also once read costs "done" with only the front priced, fixed
 * by Printful a few seconds later. Waiting for both before confirming avoids
 * confirming a half-processed order.
 */
async function placementsProcessed(
  fetchFn: typeof fetch,
  headers: Record<string, string>,
  orderId: number | string,
): Promise<boolean> {
  const r = await fetchFn(`${PRINTFUL_V2_ORDERS_URL}/${orderId}/order-items`, { headers });
  if (!r.ok) return false;
  const items = ((await r.json()) as { data?: Array<{ placements?: unknown[] }> }).data ?? [];
  return items.length > 0 && items.every((i) => (i.placements?.length ?? 0) > 0);
}

/**
 * Confirms draft order [id] (sends it to production). Waits (up to
 * pollTries × pollMs) for Printful to process the placements and calculate
 * the costs first, and retries the confirmation once. Returns an error
 * string, or null on success.
 */
export async function confirmPrintfulV2Order(
  fetchFn: typeof fetch,
  apiKey: string,
  id: number | string,
  opts: V2SubmitOptions = {},
): Promise<string | null> {
  const headers = { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' };
  const tries = opts.pollTries ?? 10;
  const pollMs = opts.pollMs ?? 2000;
  // `@{external_id}` is resolved to Printful's numeric id by the first read.
  let orderId: number | string = id;
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetchFn(`${PRINTFUL_V2_ORDERS_URL}/${id}`, { headers });
      if (r.ok) {
        const d = ((await r.json()) as V2Body).data as V2OrderData | undefined;
        if (typeof d?.id === 'number') orderId = d.id;
        if (d?.status && d.status !== 'draft') return null; // already confirmed
        if (d?.costs?.calculation_status === 'done' && (await placementsProcessed(fetchFn, headers, orderId))) break;
      }
    } catch {
      // Keep polling; the confirmation below reports a real failure.
    }
    if (pollMs > 0) await sleep(pollMs);
  }
  let last = '';
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const r = await fetchFn(`${PRINTFUL_V2_ORDERS_URL}/${orderId}/confirmation`, { method: 'POST', headers });
      if (r.ok) return null;
      const b = (await r.json().catch(() => ({}))) as V2Body;
      last = `HTTP ${r.status} ${b.error?.message ?? (typeof b.data === 'string' ? b.data : '')}`.trim();
    } catch (err) {
      last = String(err);
    }
    if (pollMs > 0) await sleep(pollMs);
  }
  return last || 'confirmation failed';
}

/**
 * Creates the order with POST /v2/orders (always a draft), then confirms it
 * when [confirm] is true. On a duplicate external_id with [confirm], an
 * existing draft is confirmed, so a crash between create and confirm heals
 * when Shopify retries the webhook.
 */
export async function submitPrintfulOrderV2(
  fetchFn: typeof fetch,
  apiKey: string,
  body: Record<string, unknown>,
  confirm: boolean,
  opts: V2SubmitOptions = {},
): Promise<V2SubmitResult> {
  const r = await fetchFn(PRINTFUL_V2_ORDERS_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${apiKey}` },
    body: JSON.stringify(body),
  });
  const json = await r.json().catch(() => ({}));
  const data = normalizeV2CreateResponse(r.status, json);
  const result: V2SubmitResult = { ok: r.ok, status: r.status, data };
  if (!confirm) return result;

  let id: number | string | undefined = data.result?.id;
  if (id === undefined && data.error?.api_error_code === 'OR-13' && typeof body.external_id === 'string') {
    id = `@${encodeURIComponent(body.external_id)}`;
  }
  if (id === undefined) return result;
  const err = await confirmPrintfulV2Order(fetchFn, apiKey, id, opts);
  if (err) {
    opts.log?.(`[printfulV2] confirmation of order ${id} failed: ${err}`);
    result.confirmError = err;
  }
  return result;
}
