// Garments other than the tee (M252): the women's fitted racerback tank.
//
// The tee's tables are keyed by its prod Shopify variant GIDs. The tank is
// keyed by a stable id instead, `roavvy:tank:<Colour>:<Size>`, which the app
// sends as its `variantId`. Each environment's Shopify store maps that id to
// its own variant (TANK_STORE_GIDS). A store without the tank's GIDs reports
// no tank price, so the app doesn't offer it there.
//
// Printful catalogue product 857 = Next Level 1533 Women's Ideal Racerback
// Tank. Front print file 12"x16" (1800x2400 @150, as the tee); back 10"x12"
// (1500x1800 @150); no outside label, so a front-only tank's Roavvy mark is
// the inside label (`label_inside`).

export type Garment = 'tee' | 'tank';

export const TANK_PRINTFUL_PRODUCT_ID = 857;
/** Printful mockup styles for 857: "Women's" front / back. */
export const TANK_MOCKUP_STYLE_FRONT = 29444;
export const TANK_MOCKUP_STYLE_BACK = 29445;
/** Inside-label print area: 2"x0.75" (Printful's label_inside area). */
export const TANK_LABEL_AREA = { top: 0, left: 0, width: 2, height: 0.75 };

export const TANK_COLOURS = ["Black", "White", "Heather Gray", "Hot Pink", "Tahiti Blue", "Cancun", "Light Orange"] as const;
export const TANK_SIZES = ["XS", "S", "M", "L", "XL", "2XL"] as const;

const KEY_PREFIX = 'roavvy:tank:';

/** The stable id of a tank variant. */
export function tankKey(colour: string, size: string): string {
  return `${KEY_PREFIX}${colour}:${size}`;
}

export function isTankKey(id: string): boolean {
  return id.startsWith(KEY_PREFIX);
}

/** The garment a (canonical) variant id belongs to. */
export function garmentOf(variantId: string): Garment {
  return isTankKey(variantId) ? 'tank' : 'tee';
}

/** Tank id → Printful catalogue variant id (GET /products/857). */
export const TANK_PRINTFUL_VARIANT_IDS: Record<string, number> = {
  'roavvy:tank:Black:XS': 22536,
  'roavvy:tank:Black:S': 22541,
  'roavvy:tank:Black:M': 22546,
  'roavvy:tank:Black:L': 22551,
  'roavvy:tank:Black:XL': 22556,
  'roavvy:tank:Black:2XL': 22561,
  'roavvy:tank:White:XS': 22540,
  'roavvy:tank:White:S': 22545,
  'roavvy:tank:White:M': 22550,
  'roavvy:tank:White:L': 22555,
  'roavvy:tank:White:XL': 22560,
  'roavvy:tank:White:2XL': 22565,
  'roavvy:tank:Heather Gray:XS': 22537,
  'roavvy:tank:Heather Gray:S': 22542,
  'roavvy:tank:Heather Gray:M': 22547,
  'roavvy:tank:Heather Gray:L': 22552,
  'roavvy:tank:Heather Gray:XL': 22557,
  'roavvy:tank:Heather Gray:2XL': 22562,
  'roavvy:tank:Hot Pink:XS': 22538,
  'roavvy:tank:Hot Pink:S': 22543,
  'roavvy:tank:Hot Pink:M': 22548,
  'roavvy:tank:Hot Pink:L': 22553,
  'roavvy:tank:Hot Pink:XL': 22558,
  'roavvy:tank:Hot Pink:2XL': 22563,
  'roavvy:tank:Tahiti Blue:XS': 22539,
  'roavvy:tank:Tahiti Blue:S': 22544,
  'roavvy:tank:Tahiti Blue:M': 22549,
  'roavvy:tank:Tahiti Blue:L': 22554,
  'roavvy:tank:Tahiti Blue:XL': 22559,
  'roavvy:tank:Tahiti Blue:2XL': 22564,
  'roavvy:tank:Cancun:XS': 23507,
  'roavvy:tank:Cancun:S': 23508,
  'roavvy:tank:Cancun:M': 23509,
  'roavvy:tank:Cancun:L': 23510,
  'roavvy:tank:Cancun:XL': 23511,
  'roavvy:tank:Cancun:2XL': 23512,
  'roavvy:tank:Light Orange:XS': 23513,
  'roavvy:tank:Light Orange:S': 23514,
  'roavvy:tank:Light Orange:M': 23515,
  'roavvy:tank:Light Orange:L': 23516,
  'roavvy:tank:Light Orange:XL': 23517,
  'roavvy:tank:Light Orange:2XL': 23518,
};

/** Tank id → Shopify variant GID, per store. */
export const TANK_STORE_GIDS: { dev: Record<string, string>; prod: Record<string, string> } = {
  // roavvy-dev.myshopify.com product gid://shopify/Product/9799209091161 (M252).
  dev: {
    'roavvy:tank:Black:XS': 'gid://shopify/ProductVariant/48153454215257',
    'roavvy:tank:Black:S': 'gid://shopify/ProductVariant/48153454248025',
    'roavvy:tank:Black:M': 'gid://shopify/ProductVariant/48153454280793',
    'roavvy:tank:Black:L': 'gid://shopify/ProductVariant/48153454313561',
    'roavvy:tank:Black:XL': 'gid://shopify/ProductVariant/48153454346329',
    'roavvy:tank:Black:2XL': 'gid://shopify/ProductVariant/48153454379097',
    'roavvy:tank:White:XS': 'gid://shopify/ProductVariant/48153454411865',
    'roavvy:tank:White:S': 'gid://shopify/ProductVariant/48153454444633',
    'roavvy:tank:White:M': 'gid://shopify/ProductVariant/48153454477401',
    'roavvy:tank:White:L': 'gid://shopify/ProductVariant/48153454510169',
    'roavvy:tank:White:XL': 'gid://shopify/ProductVariant/48153454542937',
    'roavvy:tank:White:2XL': 'gid://shopify/ProductVariant/48153454575705',
    'roavvy:tank:Heather Gray:XS': 'gid://shopify/ProductVariant/48153454608473',
    'roavvy:tank:Heather Gray:S': 'gid://shopify/ProductVariant/48153454641241',
    'roavvy:tank:Heather Gray:M': 'gid://shopify/ProductVariant/48153454674009',
    'roavvy:tank:Heather Gray:L': 'gid://shopify/ProductVariant/48153454706777',
    'roavvy:tank:Heather Gray:XL': 'gid://shopify/ProductVariant/48153454739545',
    'roavvy:tank:Heather Gray:2XL': 'gid://shopify/ProductVariant/48153454772313',
    'roavvy:tank:Hot Pink:XS': 'gid://shopify/ProductVariant/48153454805081',
    'roavvy:tank:Hot Pink:S': 'gid://shopify/ProductVariant/48153454837849',
    'roavvy:tank:Hot Pink:M': 'gid://shopify/ProductVariant/48153454870617',
    'roavvy:tank:Hot Pink:L': 'gid://shopify/ProductVariant/48153454903385',
    'roavvy:tank:Hot Pink:XL': 'gid://shopify/ProductVariant/48153454936153',
    'roavvy:tank:Hot Pink:2XL': 'gid://shopify/ProductVariant/48153454968921',
    'roavvy:tank:Tahiti Blue:XS': 'gid://shopify/ProductVariant/48153455001689',
    'roavvy:tank:Tahiti Blue:S': 'gid://shopify/ProductVariant/48153455034457',
    'roavvy:tank:Tahiti Blue:M': 'gid://shopify/ProductVariant/48153455067225',
    'roavvy:tank:Tahiti Blue:L': 'gid://shopify/ProductVariant/48153455099993',
    'roavvy:tank:Tahiti Blue:XL': 'gid://shopify/ProductVariant/48153455132761',
    'roavvy:tank:Tahiti Blue:2XL': 'gid://shopify/ProductVariant/48153455165529',
    'roavvy:tank:Cancun:XS': 'gid://shopify/ProductVariant/48153455198297',
    'roavvy:tank:Cancun:S': 'gid://shopify/ProductVariant/48153455231065',
    'roavvy:tank:Cancun:M': 'gid://shopify/ProductVariant/48153455263833',
    'roavvy:tank:Cancun:L': 'gid://shopify/ProductVariant/48153455296601',
    'roavvy:tank:Cancun:XL': 'gid://shopify/ProductVariant/48153455329369',
    'roavvy:tank:Cancun:2XL': 'gid://shopify/ProductVariant/48153455362137',
    'roavvy:tank:Light Orange:XS': 'gid://shopify/ProductVariant/48153455394905',
    'roavvy:tank:Light Orange:S': 'gid://shopify/ProductVariant/48153455427673',
    'roavvy:tank:Light Orange:M': 'gid://shopify/ProductVariant/48153455460441',
    'roavvy:tank:Light Orange:L': 'gid://shopify/ProductVariant/48153455493209',
    'roavvy:tank:Light Orange:XL': 'gid://shopify/ProductVariant/48153455525977',
    'roavvy:tank:Light Orange:2XL': 'gid://shopify/ProductVariant/48153455558745',
  },
  // z8utts-zq.myshopify.com product gid://shopify/Product/15568367157435 (owner, 2026-12-07).
  prod: {
    'roavvy:tank:Black:XS': 'gid://shopify/ProductVariant/68586358309051',
    'roavvy:tank:Black:S': 'gid://shopify/ProductVariant/68586358341819',
    'roavvy:tank:Black:M': 'gid://shopify/ProductVariant/68586358374587',
    'roavvy:tank:Black:L': 'gid://shopify/ProductVariant/68586358407355',
    'roavvy:tank:Black:XL': 'gid://shopify/ProductVariant/68586358440123',
    'roavvy:tank:Black:2XL': 'gid://shopify/ProductVariant/68586358472891',
    'roavvy:tank:White:XS': 'gid://shopify/ProductVariant/68586358505659',
    'roavvy:tank:White:S': 'gid://shopify/ProductVariant/68586358538427',
    'roavvy:tank:White:M': 'gid://shopify/ProductVariant/68586358571195',
    'roavvy:tank:White:L': 'gid://shopify/ProductVariant/68586358603963',
    'roavvy:tank:White:XL': 'gid://shopify/ProductVariant/68586358636731',
    'roavvy:tank:White:2XL': 'gid://shopify/ProductVariant/68586358669499',
    'roavvy:tank:Heather Gray:XS': 'gid://shopify/ProductVariant/68586358702267',
    'roavvy:tank:Heather Gray:S': 'gid://shopify/ProductVariant/68586358735035',
    'roavvy:tank:Heather Gray:M': 'gid://shopify/ProductVariant/68586358767803',
    'roavvy:tank:Heather Gray:L': 'gid://shopify/ProductVariant/68586358800571',
    'roavvy:tank:Heather Gray:XL': 'gid://shopify/ProductVariant/68586358833339',
    'roavvy:tank:Heather Gray:2XL': 'gid://shopify/ProductVariant/68586358866107',
    'roavvy:tank:Hot Pink:XS': 'gid://shopify/ProductVariant/68586358898875',
    'roavvy:tank:Hot Pink:S': 'gid://shopify/ProductVariant/68586358931643',
    'roavvy:tank:Hot Pink:M': 'gid://shopify/ProductVariant/68586358964411',
    'roavvy:tank:Hot Pink:L': 'gid://shopify/ProductVariant/68586358997179',
    'roavvy:tank:Hot Pink:XL': 'gid://shopify/ProductVariant/68586359029947',
    'roavvy:tank:Hot Pink:2XL': 'gid://shopify/ProductVariant/68586359062715',
    'roavvy:tank:Tahiti Blue:XS': 'gid://shopify/ProductVariant/68586359095483',
    'roavvy:tank:Tahiti Blue:S': 'gid://shopify/ProductVariant/68586359128251',
    'roavvy:tank:Tahiti Blue:M': 'gid://shopify/ProductVariant/68586359161019',
    'roavvy:tank:Tahiti Blue:L': 'gid://shopify/ProductVariant/68586359193787',
    'roavvy:tank:Tahiti Blue:XL': 'gid://shopify/ProductVariant/68586359226555',
    'roavvy:tank:Tahiti Blue:2XL': 'gid://shopify/ProductVariant/68586359259323',
    'roavvy:tank:Cancun:XS': 'gid://shopify/ProductVariant/68586359292091',
    'roavvy:tank:Cancun:S': 'gid://shopify/ProductVariant/68586359324859',
    'roavvy:tank:Cancun:M': 'gid://shopify/ProductVariant/68586359357627',
    'roavvy:tank:Cancun:L': 'gid://shopify/ProductVariant/68586359390395',
    'roavvy:tank:Cancun:XL': 'gid://shopify/ProductVariant/68586359423163',
    'roavvy:tank:Cancun:2XL': 'gid://shopify/ProductVariant/68586359455931',
    'roavvy:tank:Light Orange:XS': 'gid://shopify/ProductVariant/68586359488699',
    'roavvy:tank:Light Orange:S': 'gid://shopify/ProductVariant/68586359521467',
    'roavvy:tank:Light Orange:M': 'gid://shopify/ProductVariant/68586359554235',
    'roavvy:tank:Light Orange:L': 'gid://shopify/ProductVariant/68586359587003',
    'roavvy:tank:Light Orange:XL': 'gid://shopify/ProductVariant/68586359619771',
    'roavvy:tank:Light Orange:2XL': 'gid://shopify/ProductVariant/68586359652539',
  },
};
