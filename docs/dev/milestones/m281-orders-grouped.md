# M281: My Orders shows one card per order

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: app
(`merch_orders_screen.dart`, `merchOrdersProvider`). Needs M275 and M276.

## Design
- **Data source.** Read `merch_orders` where `uid == me` ordered by
  `createdAt desc`. Each order card loads its configs, which is at most 10.
  Legacy orders, meaning configs with a `shopifyOrderId` but no
  `merch_orders` doc, are shown as single-item orders, so history is
  unbroken. Unpaid `cart_created` configs are never listed.
- **Order card.**
  - The order number and date.
  - A thumbnail strip of the items, then "3 items".
  - The overall status badge (M273 wording plus "Partly shipped").
  - The total paid, if Shopify's order total is stored by M275.
- **Detail screen.**
  - Each item with its mockup, garment, colour, size, quantity and its own
    status.
  - One **Track parcel** for each tracking number (split shipments can have
    two).
  - **Buy again** per item, as in M235.

## Tests
- A 3-item order gives one card with 3 thumbnails and the right status.
- Legacy single orders still show; the list mixes both, newest first.
- A split shipment gives "Partly shipped" and two tracking links.

## Done when
- On dev, the M275 test order appears as one card with both designs, and
  tracking from an M276 replay shows.
