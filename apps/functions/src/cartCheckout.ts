// One Shopify checkout for the whole app cart (M274, ADR-190).
//
// `createCartCheckout` turns the buyer's cart, meaning many prepared designs
// (merch_configs written by `createMerchCart({prepareOnly: true})`) each with
// a quantity, into ONE Shopify cart and one checkoutUrl:
//  - one line per design, carrying the hidden line attribute `_merchConfigId`;
//  - a mark-free add-on line per design that needs one, with the same
//    attribute and quantity;
//  - the cart attribute `checkoutSessionId`, and no cart-level
//    `merchConfigId` (that is how shopifyOrderCreated tells the new shape from
//    the 1.1.x single-design one).
//
// Everything here is pure or takes its dependencies as arguments, so the rules
// are unit-tested without Firestore or Shopify (see __tests__/cartCheckout).

import { buildCartLines, CartLine, CartLineError } from './cartLines';
import type { Garment } from './garments';
import { Sides, sidesOf } from './pricing/pricing';
import type { ShippingQuote } from './shippingQuote';

// ── Limits (ADR-190) ──────────────────────────────────────────────────────────

export const MAX_CHECKOUT_ITEMS = 10;
export const MAX_ITEM_QUANTITY = 5;

/** The line attribute that ties a Shopify line to its merch_config. */
export const LINE_CONFIG_ATTRIBUTE = '_merchConfigId';
/** The cart attribute that ties a Shopify order to its checkout session. */
export const CART_SESSION_ATTRIBUTE = 'checkoutSessionId';

/** Why a checkout was refused; the callable maps it to an HttpsError. */
export class CheckoutError extends Error {
  constructor(
    public readonly code: 'invalid-argument' | 'failed-precondition' | 'internal',
    message: string,
  ) {
    super(message);
  }
}

export type CheckoutItem = { configId: string; quantity: number };

export type Money = { amount: string; currencyCode: string };

/** A discount code on the cart, and whether Shopify applied it (M293). */
export type CartDiscount = { code: string; applicable: boolean };

export type CartCheckoutResult = {
  checkoutUrl: string | null;
  sessionId: string | null;
  /** Before discounts. */
  subtotal: Money | null;
  notReady: string[];
  /** M293: the cart total after discounts, before shipping. */
  total?: Money | null;
  /** M293: the code sent, and whether it applies; null when none was sent. */
  discount?: CartDiscount | null;
};

/** Options beyond the items (M293). */
export type CartCheckoutOptions = {
  /** A discount code to put on the Shopify cart, already parsed. */
  discountCode?: string | null;
  /** The buyer's email, so Shopify can check customer-only codes. */
  email?: string | null;
  /**
   * Price the cart (and check the code) without starting a checkout: the
   * Shopify cart is created, but no session is written and no config changes.
   */
  preview?: boolean;
};

// ── Input ─────────────────────────────────────────────────────────────────────

/**
 * The request's items, checked: 1 to 10 items, each a non-empty configId with
 * a whole quantity from 1 to 5, and no configId twice. Throws
 * `invalid-argument` otherwise.
 */
export function parseCheckoutItems(raw: unknown): CheckoutItem[] {
  if (!Array.isArray(raw) || raw.length === 0) {
    throw new CheckoutError('invalid-argument', 'items must be a non-empty list.');
  }
  if (raw.length > MAX_CHECKOUT_ITEMS) {
    throw new CheckoutError(
      'invalid-argument',
      `A checkout can hold at most ${MAX_CHECKOUT_ITEMS} designs.`,
    );
  }
  const seen = new Set<string>();
  return raw.map((entry) => {
    const e = (entry ?? {}) as { configId?: unknown; quantity?: unknown };
    if (typeof e.configId !== 'string' || e.configId.length === 0 || e.configId.includes('/')) {
      throw new CheckoutError('invalid-argument', 'Each item needs a configId.');
    }
    if (
      typeof e.quantity !== 'number' ||
      !Number.isInteger(e.quantity) ||
      e.quantity < 1 ||
      e.quantity > MAX_ITEM_QUANTITY
    ) {
      throw new CheckoutError(
        'invalid-argument',
        `quantity must be a whole number from 1 to ${MAX_ITEM_QUANTITY}.`,
      );
    }
    if (seen.has(e.configId)) {
      throw new CheckoutError('invalid-argument', `Design ${e.configId} is listed twice.`);
    }
    seen.add(e.configId);
    return { configId: e.configId, quantity: e.quantity };
  });
}

// ── Discount code (M293) ──────────────────────────────────────────────────────

export const MAX_DISCOUNT_CODE_LENGTH = 64;

/**
 * The request's discount code, trimmed, or null when absent or empty. Codes
 * are printable ASCII without spaces, at most 64 characters; anything else is
 * `invalid-argument`. Case is kept (Shopify matches codes case-insensitively).
 */
export function parseDiscountCode(raw: unknown): string | null {
  if (raw === undefined || raw === null) return null;
  if (typeof raw !== 'string') {
    throw new CheckoutError('invalid-argument', 'discountCode must be text.');
  }
  const code = raw.trim();
  if (code.length === 0) return null;
  if (code.length > MAX_DISCOUNT_CODE_LENGTH || !/^[\x21-\x7E]+$/.test(code)) {
    throw new CheckoutError('invalid-argument', "That doesn't look like a discount code.");
  }
  return code;
}

/** The code's state on a created cart, matched case-insensitively. */
export function cartDiscount(cart: CreatedCart, code: string | null): CartDiscount | null {
  if (!code) return null;
  const found = (cart.discountCodes ?? []).find((d) => d.code.toLowerCase() === code.toLowerCase());
  return { code, applicable: found?.applicable === true };
}

// ── Readiness ─────────────────────────────────────────────────────────────────

/** The merch_config fields the checkout reads. */
export type CheckoutConfig = {
  configId?: string;
  userId?: string;
  variantId?: string | null;
  status?: string;
  designStatus?: string | null;
  frontPrintFileStoragePath?: string | null;
  backPrintFileStoragePath?: string | null;
  frontMockupUrl?: string | null;
  markFree?: boolean;
};

export type NotReadyReason =
  | 'missing'
  | 'not_owner'
  | 'ordered'
  | 'no_variant'
  | 'no_print_files'
  | 'no_mockup';

/**
 * Why [config] can't be checked out by [uid] yet, or null when it can. It must
 * exist, belong to the buyer, not be ordered already, have a variant and a
 * print file, and have its Printful mockup (the M269 rule).
 */
export function notReadyReason(config: CheckoutConfig | null, uid: string): NotReadyReason | null {
  if (!config) return 'missing';
  if (config.userId !== uid) return 'not_owner';
  if (config.status === 'ordered') return 'ordered';
  if (!config.variantId) return 'no_variant';
  if (
    config.designStatus === 'generation_error' ||
    (!config.frontPrintFileStoragePath && !config.backPrintFileStoragePath)
  ) {
    return 'no_print_files';
  }
  if (!config.frontMockupUrl) return 'no_mockup';
  return null;
}

// ── Lines ─────────────────────────────────────────────────────────────────────

export type CheckoutLine = CartLine & { attributes: Array<{ key: string; value: string }> };

export type LineDesign = {
  configId: string;
  /** The variant GID in this environment's Shopify store. */
  variantGid: string;
  quantity: number;
  markFree: unknown;
};

/**
 * The cart's lines: per design, its garment line and, when the mark was
 * removed, the add-on line, both tagged with `_merchConfigId`. The rules per
 * design are buildCartLines' (M234), so a mark-free design in a store without
 * the add-on is refused, never sold with a free mark removal.
 */
export function buildCheckoutLines(designs: LineDesign[], markFreeGid: string | null): CheckoutLine[] {
  return designs.flatMap((d) =>
    buildCartLines(d.variantGid, d.quantity, d.markFree, markFreeGid).map((line) => ({
      ...line,
      attributes: [{ key: LINE_CONFIG_ATTRIBUTE, value: d.configId }],
    })),
  );
}

// ── Shipping ──────────────────────────────────────────────────────────────────

const GARMENT_NAMES: Record<Garment, string> = {
  tee: 'The T-shirt',
  tank: 'The tank top',
  rib: 'The rib tank',
};

/**
 * Why the cart can't be shipped to the quote's country, naming the garment,
 * or null when every garment in it can go there.
 */
export function cartShippabilityError(quote: ShippingQuote, garments: Garment[]): string | null {
  if (!quote.sold) return `We don't ship to ${quote.country} yet.`;
  for (const g of garments) {
    if (!quote.garments[g]?.ships) return `${GARMENT_NAMES[g]} can't be shipped to ${quote.country}.`;
  }
  return null;
}

// ── The checkout ──────────────────────────────────────────────────────────────

export type CreatedCart = {
  id: string;
  checkoutUrl: string;
  cost?: { totalAmount?: Money; subtotalAmount?: Money };
  discountCodes?: Array<{ code: string; applicable: boolean }>;
};

export type CartCheckoutDeps = {
  /** users/{uid}/merch_configs/{configId}, or null when it doesn't exist. */
  loadConfig(uid: string, configId: string): Promise<CheckoutConfig | null>;
  /** The shipping quote for [country]; may throw (the check is then skipped). */
  quote(country: string): Promise<ShippingQuote>;
  /** The garment a canonical variant GID belongs to. */
  garmentOf(variantId: string): Garment;
  /** The variant GID in this environment's store, or null when it has none. */
  storeVariantGid(variantId: string): string | null;
  /**
   * M297: the priced variant for a design printing [sides] (falling back to
   * the existing variant itself). When absent, storeVariantGid is used.
   */
  pricedVariantGid?(variantId: string, sides: Sides): string | null;
  markFreeGid: string | null;
  /** Runs Shopify's cartCreate; throws CheckoutError on a refusal. */
  createCart(variables: {
    lines: CheckoutLine[];
    attributes: Array<{ key: string; value: string }>;
    country: string;
    discountCodes: string[];
    email: string | null;
  }): Promise<CreatedCart>;
  newSessionId(): string;
  /** Writes users/{uid}/checkoutSessions/{sessionId}. */
  writeSession(uid: string, sessionId: string, doc: Record<string, unknown>): Promise<void>;
  /** Merges [fields] into users/{uid}/merch_configs/{configId}. */
  updateConfig(uid: string, configId: string, fields: Record<string, unknown>): Promise<void>;
  now(): unknown;
  log(msg: string): void;
};

/**
 * Builds one Shopify cart for [items] (already parsed by parseCheckoutItems)
 * for [uid], shipping to [country] (already normalised and allowed by the
 * commerce gate).
 *
 * When any item isn't ready, returns its configId in `notReady` and creates
 * nothing. Otherwise creates the cart, writes the checkout session and copies
 * each quantity onto its merch_config.
 */
export async function runCartCheckout(
  deps: CartCheckoutDeps,
  uid: string,
  items: CheckoutItem[],
  country: string,
  options: CartCheckoutOptions = {},
): Promise<CartCheckoutResult> {
  const code = options.discountCode ?? null;
  const configs = await Promise.all(items.map((i) => deps.loadConfig(uid, i.configId)));

  const notReady: string[] = [];
  items.forEach((item, i) => {
    const reason = notReadyReason(configs[i], uid);
    if (reason) {
      deps.log(`[checkout] ${item.configId} not ready: ${reason}`);
      notReady.push(item.configId);
    }
  });
  if (notReady.length > 0) {
    return { checkoutUrl: null, sessionId: null, subtotal: null, notReady };
  }
  const ready = configs as CheckoutConfig[];

  // M270: the store must sell to the country and every garment must ship
  // there. A quote that can't be fetched doesn't block the order.
  const garments = [...new Set(ready.map((c) => deps.garmentOf(c.variantId as string)))];
  let quote: ShippingQuote | null = null;
  try {
    quote = await deps.quote(country);
  } catch (e) {
    deps.log(`[checkout] shipping check skipped: ${e}`);
  }
  if (quote) {
    const problem = cartShippabilityError(quote, garments);
    if (problem) throw new CheckoutError('failed-precondition', problem);
  }

  const designs: LineDesign[] = items.map((item, i) => {
    // M297: the variant priced for what the design prints, from its stored
    // print files (never from the request).
    const variantId = ready[i].variantId as string;
    const gid = deps.pricedVariantGid
      ? deps.pricedVariantGid(variantId, sidesOf(ready[i]))
      : deps.storeVariantGid(variantId);
    if (!gid) {
      throw new CheckoutError('failed-precondition', 'This product is not available in this environment.');
    }
    return { configId: item.configId, variantGid: gid, quantity: item.quantity, markFree: ready[i].markFree };
  });

  let lines: CheckoutLine[];
  try {
    lines = buildCheckoutLines(designs, deps.markFreeGid);
  } catch (e) {
    if (e instanceof CartLineError) throw new CheckoutError(e.code, e.message);
    throw e;
  }

  // M293: the email only goes with a code, so customer-only codes can be
  // checked; without a code the checkout is exactly as before.
  const email = code && options.email ? options.email : null;

  if (options.preview) {
    const cart = await deps.createCart({ lines, attributes: [], country, discountCodes: code ? [code] : [], email });
    deps.log(`[checkout] preview: ${items.length} designs${code ? `, code applicable=${cartDiscount(cart, code)?.applicable}` : ''}`);
    return {
      checkoutUrl: null,
      sessionId: null,
      subtotal: cart.cost?.subtotalAmount ?? cart.cost?.totalAmount ?? null,
      total: cart.cost?.totalAmount ?? null,
      discount: cartDiscount(cart, code),
      notReady: [],
    };
  }

  const sessionId = deps.newSessionId();
  const cart = await deps.createCart({
    lines,
    attributes: [{ key: CART_SESSION_ATTRIBUTE, value: sessionId }],
    country,
    discountCodes: code ? [code] : [],
    email,
  });

  const now = deps.now();
  await deps.writeSession(uid, sessionId, {
    sessionId,
    uid,
    items,
    shopifyCartId: cart.id,
    checkoutUrl: cart.checkoutUrl,
    country,
    ...(code ? { discountCode: code } : {}),
    status: 'open',
    createdAt: now,
    updatedAt: now,
  });
  // Printful orders are built from configs (M275), so each one carries the
  // quantity last checked out. The order itself uses the paid line quantity.
  await Promise.all(
    items.map((item) =>
      deps.updateConfig(uid, item.configId, {
        quantity: item.quantity,
        checkoutSessionId: sessionId,
        updatedAt: now,
      }),
    ),
  );
  deps.log(`[checkout] session ${sessionId}: ${items.length} designs, cart ${cart.id}`);

  return {
    checkoutUrl: cart.checkoutUrl,
    sessionId,
    subtotal: cart.cost?.subtotalAmount ?? cart.cost?.totalAmount ?? null,
    total: cart.cost?.totalAmount ?? null,
    discount: cartDiscount(cart, code),
    notReady: [],
  };
}

// ── Shopify cartCreate response ───────────────────────────────────────────────

/**
 * The created cart from a Storefront cartCreate response, or a CheckoutError
 * with the same codes createMerchCart uses.
 */
export function parseCartCreateResponse(httpOk: boolean, httpStatus: number, body: unknown): CreatedCart {
  if (!httpOk) throw new CheckoutError('internal', `Shopify request failed: ${httpStatus}`);
  const data = body as {
    data?: { cartCreate?: { cart?: CreatedCart | null; userErrors?: Array<{ message: string }> } };
    errors?: Array<{ message: string }>;
  };
  if (data?.errors && data.errors.length > 0) throw new CheckoutError('internal', data.errors[0].message);
  const cartCreate = data?.data?.cartCreate;
  if (!cartCreate) throw new CheckoutError('internal', 'Shopify returned no cartCreate data.');
  if (cartCreate.userErrors && cartCreate.userErrors.length > 0) {
    throw new CheckoutError('invalid-argument', cartCreate.userErrors[0].message);
  }
  if (!cartCreate.cart) throw new CheckoutError('internal', 'Shopify cartCreate returned no cart.');
  return cartCreate.cart;
}

// ── prepareOnly price (createMerchCart) ───────────────────────────────────────

/**
 * The price of [quantity] garments, plus the mark-free add-on for each when
 * [addOnPrice] is given, from Shopify's unit prices. Null when a price is
 * missing or the currencies differ. Used by `createMerchCart({prepareOnly})`,
 * which has no cart to read a total from.
 */
export function preparedTotal(
  unitPrice: Money | null | undefined,
  addOnPrice: Money | null | undefined,
  markFree: boolean,
  quantity: number,
): Money | null {
  if (!unitPrice) return null;
  const unit = Number(unitPrice.amount);
  if (!Number.isFinite(unit)) return null;
  let each = unit;
  if (markFree) {
    if (!addOnPrice || addOnPrice.currencyCode !== unitPrice.currencyCode) return null;
    const addOn = Number(addOnPrice.amount);
    if (!Number.isFinite(addOn)) return null;
    each += addOn;
  }
  return { amount: (each * quantity).toFixed(2), currencyCode: unitPrice.currencyCode };
}
