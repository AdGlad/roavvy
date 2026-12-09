# M256 — The tanks' cart mockup: front and back on one image

Owner goal (2026-12-08): the Printful mockup in the cart should always be
front and back on a single image, like the tee's. The two tanks showed only a
front view on a model.

## Cause

The tee asks Printful for style 24458, "Collage (Front and Back)", one image.
Neither tank (857 racerback, 780 micro-rib) offers a collage style, so M252
and M253 asked for the "Women's" front (a model).

## Change

- Tanks ask for the **Ghost** front and back styles (no model):
  - 857: 26124 / 26125
  - 780: 22781 / 22782
- `printfulMockupWebhook` takes both views (`frontAndBack`, matched by style,
  then by view) and joins them (`composeFrontBack`, sharp) the way the tee's
  collage looks: a square, transparent 1000² image, the back view top-left
  and the front view bottom-right, overlapping it, each at 75%.
- The image is saved to `mockup_collages/<configId>.png` with a Firebase
  download token (a link that doesn't expire), then written to the config
  and cart items as `frontMockupUrl`.
- On any failure the front view alone is kept, so the cart always has a
  picture.
- The tee is unchanged.

Checked by hand against real Printful ghost mockups (sharp is mocked in the
functions tests). Tests: `src/__tests__/mockupCollage.test.ts`.
