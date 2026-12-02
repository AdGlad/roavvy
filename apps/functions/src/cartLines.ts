// Shopify cart lines for createMerchCart (M234).
//
// One line for the tee; a second for the mark-free add-on when the traveller
// removed the Roavvy mark. Pure, so the rules are unit-tested without a cart.

export type CartLine = { merchandiseId: string; quantity: number };

/** Why the lines could not be built; mapped to an HttpsError by the caller. */
export class CartLineError extends Error {
  constructor(
    public readonly code: 'invalid-argument' | 'failed-precondition',
    message: string,
  ) {
    super(message);
  }
}

/**
 * The cart's lines.
 *
 * [markFree] is the request field: absent/false prints the mark (one line);
 * true adds the add-on ([markFreeGid], one per tee). Anything else is
 * refused, and so is `true` in a store that doesn't sell the add-on (prod
 * until its product exists) — never a free mark removal, never a guessed
 * product.
 */
export function buildCartLines(
  teeGid: string,
  quantity: number,
  markFree: unknown,
  markFreeGid: string | null,
): CartLine[] {
  if (markFree !== undefined && markFree !== null && typeof markFree !== 'boolean') {
    throw new CartLineError('invalid-argument', 'markFree must be a boolean.');
  }
  const lines: CartLine[] = [{ merchandiseId: teeGid, quantity }];
  if (markFree !== true) return lines;
  if (!markFreeGid) {
    throw new CartLineError(
      'failed-precondition',
      'Removing the Roavvy mark is not available in this store yet.',
    );
  }
  lines.push({ merchandiseId: markFreeGid, quantity });
  return lines;
}
