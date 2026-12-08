// Shared product enum and variant GID lookup tables for the Roavvy merch
// commerce flow.
//
// Extracted from MerchVariantScreen / MerchProductBrowserScreen in M55
// (ADR-107) to allow LocalMockupPreviewScreen to use the same data without
// duplication. Source of truth: docs/engineering/commerce_api_contracts.md
//
// IMPORTANT: Keep in sync with Shopify product/variant data.

/// Products available in the Roavvy store.
///
/// Previously defined in [MerchProductBrowserScreen] (now deprecated). Moved
/// here in M55 so that LocalMockupPreviewScreen and ProductMockupSpecs can
/// reference it without depending on the deprecated screen (ADR-107).
enum MerchProduct {
  tshirt(
    name: 'Roavvy Test Tee',
    tagline: 'Wear your world',
    // Placeholder shown only until the live per-buyer Shopify price loads
    // (M195) — default market AU$, never a hardcoded £.
    fromPrice: 'AU\$59.99',
    gid: 'gid://shopify/Product/8357194694843',
  ),
  poster(
    name: 'Roavvy Travel Poster',
    tagline: 'Frame the journey',
    fromPrice: 'AU\$49.99',
    gid: 'gid://shopify/Product/8357218353339',
  );

  const MerchProduct({
    required this.name,
    required this.tagline,
    required this.fromPrice,
    required this.gid,
  });

  final String name;
  final String tagline;
  final String fromPrice;
  final String gid;
}

/// The store's t-shirt variant colours, by their Shopify option label.
///
/// Two labels are misnomers held for compatibility: the variants behind
/// **'Blue'** and **'Grey'** are in fact Printful's **Navy** (catalog 496…620)
/// and **Heather Grey** (22352…22356) — see `PRINTFUL_VARIANT_IDS` in
/// `apps/functions/src/printDimensions.ts`, verified against Printful on
/// 2026-03-24. Renaming them would orphan the GID keys and every cart item
/// already written with the old label, so the names stay and the truth is
/// recorded here.
const tshirtColors = ['Black', 'White', 'Blue', 'Grey', 'Red'];
const tshirtSizes = ['S', 'M', 'L', 'XL', '2XL'];
const posterPapers = ['Enhanced Matte', 'Luster', 'Fine Art'];

/// The women's racerback tank (M252, Next Level 1533): its colours as
/// `(#hex, Shopify option label)`, the label also Printful's colour name.
/// The hex is the preview tint (Heather Gray a shade darker than Printful's
/// #ededed swatch so it reads as grey on screen).
const tankGarments = <(String, String)>[
  ('#131313', 'Black'),
  ('#FFFFFF', 'White'),
  ('#CFCFCF', 'Heather Gray'),
  ('#FF7289', 'Hot Pink'),
  ('#52C7BD', 'Tahiti Blue'),
  ('#C2FAF9', 'Cancun'),
  ('#FF9967', 'Light Orange'),
];
const tankSizes = ['XS', 'S', 'M', 'L', 'XL', '2XL'];

/// The tank's variant id: a stable key the server maps to each store's
/// Shopify variant (`apps/functions/src/garments.ts`), not a Shopify GID.
String tankVariantId(String colour, String size) => 'roavvy:tank:$colour:$size';

/// The women's micro-rib tank (M253, Bella+Canvas 1012): colours as
/// `(#hex, Shopify option label)` — friendly names; the server maps them to
/// Printful's ("Solid Navy Blend").
const ribGarments = <(String, String)>[
  ('#151515', 'Black'),
  ('#FFFFFF', 'White'),
  ('#243048', 'Navy'),
  ('#C3DBF0', 'Baby Blue'),
  ('#FFD7DE', 'Pink'),
  ('#9E9E9E', 'Athletic Heather'),
];

/// The micro-rib tank's variant id (server-mapped, like [tankVariantId]).
String ribVariantId(String colour, String size) => 'roavvy:rib:$colour:$size';
const posterSizes = ['12x18in', '18x24in', '24x36in', 'A3', 'A4'];

/// Maps (color, size) → Shopify ProductVariant GID for the T-shirt.
const Map<(String, String), String> tshirtGids = {
  ('Black', 'S'): 'gid://shopify/ProductVariant/47577103466683',
  ('Black', 'M'): 'gid://shopify/ProductVariant/47577103499451',
  ('Black', 'L'): 'gid://shopify/ProductVariant/47577103532219',
  ('Black', 'XL'): 'gid://shopify/ProductVariant/47577103564987',
  ('Black', '2XL'): 'gid://shopify/ProductVariant/47577103597755',
  ('White', 'S'): 'gid://shopify/ProductVariant/47577103630523',
  ('White', 'M'): 'gid://shopify/ProductVariant/47577103663291',
  ('White', 'L'): 'gid://shopify/ProductVariant/47577103696059',
  ('White', 'XL'): 'gid://shopify/ProductVariant/47577103728827',
  ('White', '2XL'): 'gid://shopify/ProductVariant/47577103761595',
  ('Blue', 'S'): 'gid://shopify/ProductVariant/47577103794363',
  ('Blue', 'M'): 'gid://shopify/ProductVariant/47577103827131',
  ('Blue', 'L'): 'gid://shopify/ProductVariant/47577103859899',
  ('Blue', 'XL'): 'gid://shopify/ProductVariant/47577103892667',
  ('Blue', '2XL'): 'gid://shopify/ProductVariant/47577103925435',
  ('Grey', 'S'): 'gid://shopify/ProductVariant/47577103958203',
  ('Grey', 'M'): 'gid://shopify/ProductVariant/47577103990971',
  ('Grey', 'L'): 'gid://shopify/ProductVariant/47577104023739',
  ('Grey', 'XL'): 'gid://shopify/ProductVariant/47577104056507',
  ('Grey', '2XL'): 'gid://shopify/ProductVariant/47577104089275',
  ('Red', 'S'): 'gid://shopify/ProductVariant/47577104122043',
  ('Red', 'M'): 'gid://shopify/ProductVariant/47577104154811',
  ('Red', 'L'): 'gid://shopify/ProductVariant/47577104187579',
  ('Red', 'XL'): 'gid://shopify/ProductVariant/47577104220347',
  ('Red', '2XL'): 'gid://shopify/ProductVariant/47577104253115',
};

/// Maps (paper, size) → Shopify ProductVariant GID for the Poster.
const Map<(String, String), String> posterGids = {
  ('Enhanced Matte', '12x18in'): 'gid://shopify/ProductVariant/47577104318651',
  ('Enhanced Matte', '18x24in'): 'gid://shopify/ProductVariant/47577104351419',
  ('Enhanced Matte', '24x36in'): 'gid://shopify/ProductVariant/47577104384187',
  ('Enhanced Matte', 'A3'): 'gid://shopify/ProductVariant/47577104416955',
  ('Enhanced Matte', 'A4'): 'gid://shopify/ProductVariant/47577104449723',
  ('Luster', '12x18in'): 'gid://shopify/ProductVariant/47577104482491',
  ('Luster', '18x24in'): 'gid://shopify/ProductVariant/47577104515259',
  ('Luster', '24x36in'): 'gid://shopify/ProductVariant/47577104548027',
  ('Luster', 'A3'): 'gid://shopify/ProductVariant/47577104580795',
  ('Luster', 'A4'): 'gid://shopify/ProductVariant/47577104613563',
  ('Fine Art', '12x18in'): 'gid://shopify/ProductVariant/47577104646331',
  ('Fine Art', '18x24in'): 'gid://shopify/ProductVariant/47577104679099',
  ('Fine Art', '24x36in'): 'gid://shopify/ProductVariant/47577104711867',
  ('Fine Art', 'A3'): 'gid://shopify/ProductVariant/47577104744635',
  ('Fine Art', 'A4'): 'gid://shopify/ProductVariant/47577104777403',
};

/// Print canvas dimensions used for on-device image processing (mirrors
/// `apps/functions/src/printDimensions.ts`).
class MerchPrintDimensions {
  final int widthPx;
  final int heightPx;
  final int dpi;
  final bool transparent;

  const MerchPrintDimensions({
    required this.widthPx,
    required this.heightPx,
    required this.dpi,
    required this.transparent,
  });
}

// Verified via Printful API: GET /mockup-generator/printfiles/12
// printfile_id 1: 1800×2400 at 150 DPI = 12"×16". Matches server-side printDimensions.ts.
const _tshirtDims = MerchPrintDimensions(
  widthPx: 1800,
  heightPx: 2400,
  dpi: 150,
  transparent: true,
);

const _posterDimsBySize = <String, MerchPrintDimensions>{
  '12x18in': MerchPrintDimensions(
    widthPx: 3600,
    heightPx: 5400,
    dpi: 300,
    transparent: false,
  ),
  '18x24in': MerchPrintDimensions(
    widthPx: 5400,
    heightPx: 7200,
    dpi: 300,
    transparent: false,
  ),
  '24x36in': MerchPrintDimensions(
    widthPx: 7200,
    heightPx: 10800,
    dpi: 300,
    transparent: false,
  ),
  'A3': MerchPrintDimensions(
    widthPx: 3508,
    heightPx: 4961,
    dpi: 300,
    transparent: false,
  ),
  'A4': MerchPrintDimensions(
    widthPx: 2480,
    heightPx: 3508,
    dpi: 300,
    transparent: false,
  ),
};

/// Returns the print dimensions for the given product + size combination.
///
/// Returns null for unknown combinations (should not occur in production).
MerchPrintDimensions? resolvePrintDimensions({
  required MerchProduct product,
  String size = '',
}) {
  if (product == MerchProduct.tshirt) return _tshirtDims;
  return _posterDimsBySize[size];
}

/// Resolves the Shopify ProductVariant GID for the given product configuration.
///
/// **Throws** when the combination has no variant. It used to return the first
/// GID instead, which meant an unstocked colour silently resolved to a black
/// size S — taking payment for one shirt and shipping another, with nothing
/// logged. A configuration that cannot be made must fail loudly and early;
/// [variantExists] is the way to ask without throwing.
String resolveVariantGid({
  required MerchProduct product,
  required String colour,
  required String size,
  String paper = 'Enhanced Matte',
}) {
  if (product == MerchProduct.tshirt) {
    final gid = tshirtGids[(colour, size)];
    if (gid == null) {
      throw StateError(
        'No t-shirt variant for colour "$colour" size "$size". '
        'The picker offered a garment the store does not carry.',
      );
    }
    return gid;
  }
  final gid = posterGids[(paper, size)];
  if (gid == null) {
    throw StateError('No poster variant for paper "$paper" size "$size".');
  }
  return gid;
}

/// Whether a configuration can actually be ordered — the non-throwing question
/// a picker should ask before offering something.
bool variantExists({
  required MerchProduct product,
  required String colour,
  required String size,
  String paper = 'Enhanced Matte',
}) =>
    product == MerchProduct.tshirt
        ? tshirtGids.containsKey((colour, size))
        : posterGids.containsKey((paper, size));
