# M274–M282 shared contract (server ↔ app)

Fixed before the parallel build, so the server, cart, tee-screen and orders
work can proceed independently. Change it only on purpose, and update every
side that uses it.

## Cart item `users/{uid}/cartItems/{configId}` (app writes)
- New field `quantity` (int, 1–5, default 1 when missing).
- The other fields are unchanged.

## `createMerchCart` (existing callable)
- New optional input `prepareOnly: boolean`.
- When true, the server writes the merch_config and starts the Printful
  mockup, as today, but creates **no Shopify cart**.
  - It returns `{ merchConfigId, checkoutUrl: null, cartId: null, totalPrice, frontMockupUrl: null, backMockupUrl: null }`.
- When the flag is false or missing, behaviour is exactly as today (1.1.x
  apps).

## `createCartCheckout` (new callable)
- Input:
  `{ items: [{ configId: string, quantity: int 1..5 }], buyerCountry?: string }`
  - 1–10 items, unique configIds.
- Output:
  `{ checkoutUrl: string|null, sessionId: string|null, subtotal: {amount: string, currencyCode: string}|null, notReady: string[] }`
- If `notReady` is not empty (no mockup yet, or not the buyer's config, or
  already ordered), `checkoutUrl` and `sessionId` are null and no Shopify
  cart is created.
- Errors are HttpsError: `permission-denied` (commerce gate),
  `failed-precondition` (country not sold, or a garment not shippable; the
  message names it), `invalid-argument`.
- The Shopify cart:
  - one line per design with the line attribute `_merchConfigId`, plus a
    mark-free add-on line with the same attribute;
  - the cart attribute `checkoutSessionId = sessionId`.

## Checkout session `users/{uid}/checkoutSessions/{sessionId}` (server writes; the owner can read)
- `{ items: [{configId, quantity}], shopifyCartId, checkoutUrl, country, status, shopifyOrderId?, failedConfigIds?: string[], createdAt, updatedAt }`
- `status`: `open` → `paid` (order webhook) → `submitted` (Printful order
  created for every item) | `partial` (some items' print files failed;
  `failedConfigIds`) | `failed`.

## Order `merch_orders/{shopifyOrderId}` (server writes; read where `uid == auth.uid`)
- `{ uid, shopifyOrderId, orderName, items: [{configId, quantity}], configIds: string[], printfulOrderId?, status, fulfilmentStatus?, shipments: [{carrier, trackingNumber, trackingUrl, configIds: string[], shippedAt}], deliveredAt?, totalPrice?: {amount, currencyCode}, country, createdAt, updatedAt }`
- `status`: `ordered` | `submitted` | `partial` | `failed`.
- `fulfilmentStatus`, with M273 values plus one new value:
  - `in_production`, `shipped`, `delivered`, `failed`, `canceled`, `on_hold`,
    `returned`;
  - `partly_shipped`, which is new.
- Each merch_config in the order also gets `orderGroupId = shopifyOrderId`,
  plus the M273 fields as today. Each cart item gets `status: purchased`.
- **Legacy orders** (1.1.x, the cart-level `merchConfigId` attribute) also get
  a `merch_orders` doc, with one item. Older orders created before this change
  have none; the app shows them from their configs.

## Indexes
- `merch_orders`: `uid` ASC + `createdAt` DESC.
