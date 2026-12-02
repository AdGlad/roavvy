// Carries a finished Printful mockup onto the user's cart items.
//
// The mockup is generated asynchronously: createMerchCart returns before
// Printful has finished, so the cart item is written with no frontMockupUrl.
// printfulMockupWebhook calls this once the MerchConfig is updated, so the cart
// shows the image whichever app flow created the item, and even when the app
// is no longer on screen.

/** The minimal Firestore surface this needs (keeps it unit-testable). */
export interface CartItemsSource {
  collection(name: 'cartItems'): {
    where(field: 'merchConfigId', op: '==', value: string): {
      get(): Promise<{ docs: Array<{ ref: { update(data: Record<string, unknown>): Promise<unknown> } }> }>;
    };
  };
}

/**
 * Sets [frontMockupUrl] on every cart item of [userRef] whose merchConfigId is
 * [configId]. Returns how many items were updated. Never throws: a failure here
 * must not make Printful retry the webhook, and the MerchConfig already holds
 * the URL.
 */
export async function propagateMockupToCartItems(
  userRef: CartItemsSource | null | undefined,
  configId: string,
  frontMockupUrl: string | null,
  updatedAt: unknown,
): Promise<number> {
  if (!userRef || !configId || !frontMockupUrl) return 0;
  try {
    const snap = await userRef
      .collection('cartItems')
      .where('merchConfigId', '==', configId)
      .get();
    await Promise.all(
      snap.docs.map((d) => d.ref.update({ frontMockupUrl, updatedAt })),
    );
    return snap.docs.length;
  } catch (e) {
    console.warn(`[printfulMockupWebhook] cart item mockup update failed for ${configId}: ${e}`);
    return 0;
  }
}

/**
 * Marks every cart item of [userRef] made from [configId] as purchased once
 * Shopify reports the order (shopifyOrderCreated). The app's cart hides
 * purchased items and its checkout screen waits for this status to show the
 * thank-you screen. Returns how many items were updated; never throws, so a
 * failure here cannot stop the Printful order.
 */
export async function markCartItemsPurchased(
  userRef: CartItemsSource | null | undefined,
  configId: string,
  shopifyOrderId: string,
  updatedAt: unknown,
): Promise<number> {
  if (!userRef || !configId) return 0;
  try {
    const snap = await userRef
      .collection('cartItems')
      .where('merchConfigId', '==', configId)
      .get();
    await Promise.all(
      snap.docs.map((d) =>
        d.ref.update({ status: 'purchased', shopifyOrderId, updatedAt }),
      ),
    );
    return snap.docs.length;
  } catch (e) {
    console.warn(`[shopifyOrderCreated] cart item purchased update failed for ${configId}: ${e}`);
    return 0;
  }
}
