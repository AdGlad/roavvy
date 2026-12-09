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

import placementsFixture from './assets/garment_placements.json';

export type Garment = 'tee' | 'tank' | 'rib';

// ── What each garment prints (M259) ──────────────────────────────────────────
//
// One table, from `assets/garment_placements.json` (what Printful's catalogue
// says, checked by scripts/check_printful_placements.mjs). The app's
// GarmentKind is held to the same file by a Dart test.

export type Face = 'front' | 'back';
export type LabelPlacement = 'label_inside' | 'label_outside';
/** A print area in inches, as a Printful v2 layer position. */
export type Area = { top: number; left: number; width: number; height: number };

export type GarmentPlacement = {
  printfulProductId: number;
  /** The faces Printful prints, front first. */
  faces: Face[];
  /** Each face's whole print area. */
  areas: Partial<Record<Face, Area>>;
  /** The label the Roavvy mark prints as when no back prints. */
  label: LabelPlacement;
  labelArea: Area;
};

type FixtureGarment = {
  printfulProductId: number;
  faces: Partial<Record<Face, { width: number; height: number }>>;
  markLabel: string;
  markLabelArea: { width: number; height: number };
};

function fromFixture(g: FixtureGarment): GarmentPlacement {
  const faces = (['front', 'back'] as Face[]).filter((f) => !!g.faces[f]);
  const areas: Partial<Record<Face, Area>> = {};
  for (const f of faces) {
    areas[f] = { top: 0, left: 0, width: g.faces[f]!.width, height: g.faces[f]!.height };
  }
  return {
    printfulProductId: g.printfulProductId,
    faces,
    areas,
    label: g.markLabel as LabelPlacement,
    labelArea: { top: 0, left: 0, ...g.markLabelArea },
  };
}

const fixture = placementsFixture.garments as Record<Garment, FixtureGarment>;

export const GARMENT_PLACEMENTS: Record<Garment, GarmentPlacement> = {
  tee: fromFixture(fixture.tee),
  tank: fromFixture(fixture.tank),
  rib: fromFixture(fixture.rib),
};

/** The faces a design prints that [garment] can't (empty when all allowed). */
export function disallowedFaces(garment: Garment, prints: { front: boolean; back: boolean }): Face[] {
  const allowed = GARMENT_PLACEMENTS[garment].faces;
  return (['front', 'back'] as Face[]).filter((f) => prints[f] && !allowed.includes(f));
}

/** The 400 message for [disallowedFaces], or null when the design is fine. */
export function facesError(garment: Garment, prints: { front: boolean; back: boolean }): string | null {
  const bad = disallowedFaces(garment, prints);
  if (bad.length === 0) return null;
  const can = GARMENT_PLACEMENTS[garment].faces.join(' and ');
  return `This ${garment} can't print on the ${bad.join(' or ')}: it prints on the ${can} only. Update the app and choose a layout again.`;
}

export const TANK_PRINTFUL_PRODUCT_ID = 857;
/** Printful mockup styles for 857: "Women's" front / back. */
export const TANK_MOCKUP_STYLE_FRONT = 29444;
export const TANK_MOCKUP_STYLE_BACK = 29445;
/** M256: "Ghost" front / back (no model) — joined into the cart's
 * front-and-back image, like the tee's collage. */
export const TANK_GHOST_STYLE_FRONT = 26124;
export const TANK_GHOST_STYLE_BACK = 26125;
/** Inside-label print area: 2"x0.75" (Printful's label_inside area). */
export const TANK_LABEL_AREA = GARMENT_PLACEMENTS.tank.labelArea;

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
  if (isTankKey(variantId)) return 'tank';
  if (isRibKey(variantId)) return 'rib';
  return 'tee';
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

// ── Women's micro-rib tank (M253) ─────────────────────────────────────────────
//
// Printful catalogue product 780 = Bella+Canvas 1012 Women's Micro-Rib Tank.
// Front and back print files are both 7"x8" (1050x1200 @150). It has an
// outside label (3"x3"), so its mark works as the tee's. Keys
// `roavvy:rib:<Colour>:<Size>`; Shopify option names are friendly ("Navy")
// while Printful's are "Solid Navy Blend".

export const RIB_PRINTFUL_PRODUCT_ID = 780;
/** Printful mockup styles for 780: "Women's" front / back. */
export const RIB_MOCKUP_STYLE_FRONT = 22786;
export const RIB_MOCKUP_STYLE_BACK = 22787;
/** M256: "Ghost" front / back (no model), joined for the cart. */
export const RIB_GHOST_STYLE_FRONT = 22781;
export const RIB_GHOST_STYLE_BACK = 22782;

/** M256: a tank's ghost front / back styles; null for the tee (its collage
 * style is one image already). */
export function ghostStyles(garment: Garment): { front: number; back: number } | null {
  if (garment === 'tank') return { front: TANK_GHOST_STYLE_FRONT, back: TANK_GHOST_STYLE_BACK };
  if (garment === 'rib') return { front: RIB_GHOST_STYLE_FRONT, back: RIB_GHOST_STYLE_BACK };
  return null;
}

/** The tee's "Collage (Front and Back)" mockup style (one image). */
export const TEE_COLLAGE_STYLE = 24458;

/**
 * M259: the mockup styles to request for a design printing [prints]. A tank
 * asks only for the ghost view of each face that prints — front only, back
 * only, or both (joined by the webhook) — so the cart never shows a blank
 * side. The tee keeps its one-image collage style.
 */
export function mockupStyleIds(garment: Garment, prints: { front: boolean; back: boolean }): number[] {
  const styles = ghostStyles(garment);
  if (!styles) return [TEE_COLLAGE_STYLE];
  const ids = [
    ...(prints.front ? [styles.front] : []),
    ...(prints.back ? [styles.back] : []),
  ];
  return ids.length > 0 ? ids : [styles.front];
}

/** The rib tank's front / back print area, in inches. */
export const RIB_PRINT_AREA = GARMENT_PLACEMENTS.rib.areas.front!;

export const RIB_COLOURS = ["Black", "White", "Navy", "Baby Blue", "Pink", "Athletic Heather"] as const;
export const RIB_SIZES = ["XS", "S", "M", "L", "XL", "2XL"] as const;

const RIB_PREFIX = 'roavvy:rib:';

/** The stable id of a micro-rib tank variant. */
export function ribKey(colour: string, size: string): string {
  return `${RIB_PREFIX}${colour}:${size}`;
}

export function isRibKey(id: string): boolean {
  return id.startsWith(RIB_PREFIX);
}

/** Rib id → Printful catalogue variant id (GET /products/780). */
export const RIB_PRINTFUL_VARIANT_IDS: Record<string, number> = {
  'roavvy:rib:Black:XS': 20131,
  'roavvy:rib:Black:S': 20138,
  'roavvy:rib:Black:M': 20145,
  'roavvy:rib:Black:L': 20152,
  'roavvy:rib:Black:XL': 20159,
  'roavvy:rib:Black:2XL': 20166,
  'roavvy:rib:White:XS': 20135,
  'roavvy:rib:White:S': 20142,
  'roavvy:rib:White:M': 20149,
  'roavvy:rib:White:L': 20156,
  'roavvy:rib:White:XL': 20163,
  'roavvy:rib:White:2XL': 20170,
  'roavvy:rib:Navy:XS': 20132,
  'roavvy:rib:Navy:S': 20139,
  'roavvy:rib:Navy:M': 20146,
  'roavvy:rib:Navy:L': 20153,
  'roavvy:rib:Navy:XL': 20160,
  'roavvy:rib:Navy:2XL': 20167,
  'roavvy:rib:Baby Blue:XS': 20130,
  'roavvy:rib:Baby Blue:S': 20137,
  'roavvy:rib:Baby Blue:M': 20144,
  'roavvy:rib:Baby Blue:L': 20151,
  'roavvy:rib:Baby Blue:XL': 20158,
  'roavvy:rib:Baby Blue:2XL': 20165,
  'roavvy:rib:Pink:XS': 20133,
  'roavvy:rib:Pink:S': 20140,
  'roavvy:rib:Pink:M': 20147,
  'roavvy:rib:Pink:L': 20154,
  'roavvy:rib:Pink:XL': 20161,
  'roavvy:rib:Pink:2XL': 20168,
  'roavvy:rib:Athletic Heather:XS': 20129,
  'roavvy:rib:Athletic Heather:S': 20136,
  'roavvy:rib:Athletic Heather:M': 20143,
  'roavvy:rib:Athletic Heather:L': 20150,
  'roavvy:rib:Athletic Heather:XL': 20157,
  'roavvy:rib:Athletic Heather:2XL': 20164,
};

/** Rib id → Shopify variant GID, per store. */
export const RIB_STORE_GIDS: { dev: Record<string, string>; prod: Record<string, string> } = {
  // roavvy-dev.myshopify.com product gid://shopify/Product/9804523995225 (M253).
  dev: {
    'roavvy:rib:Black:XS': 'gid://shopify/ProductVariant/48187743764569',
    'roavvy:rib:Black:S': 'gid://shopify/ProductVariant/48187743797337',
    'roavvy:rib:Black:M': 'gid://shopify/ProductVariant/48187743830105',
    'roavvy:rib:Black:L': 'gid://shopify/ProductVariant/48187743862873',
    'roavvy:rib:Black:XL': 'gid://shopify/ProductVariant/48187743895641',
    'roavvy:rib:Black:2XL': 'gid://shopify/ProductVariant/48187743928409',
    'roavvy:rib:White:XS': 'gid://shopify/ProductVariant/48187743961177',
    'roavvy:rib:White:S': 'gid://shopify/ProductVariant/48187743993945',
    'roavvy:rib:White:M': 'gid://shopify/ProductVariant/48187744026713',
    'roavvy:rib:White:L': 'gid://shopify/ProductVariant/48187744059481',
    'roavvy:rib:White:XL': 'gid://shopify/ProductVariant/48187744092249',
    'roavvy:rib:White:2XL': 'gid://shopify/ProductVariant/48187744125017',
    'roavvy:rib:Navy:XS': 'gid://shopify/ProductVariant/48187744157785',
    'roavvy:rib:Navy:S': 'gid://shopify/ProductVariant/48187744190553',
    'roavvy:rib:Navy:M': 'gid://shopify/ProductVariant/48187744223321',
    'roavvy:rib:Navy:L': 'gid://shopify/ProductVariant/48187744256089',
    'roavvy:rib:Navy:XL': 'gid://shopify/ProductVariant/48187744288857',
    'roavvy:rib:Navy:2XL': 'gid://shopify/ProductVariant/48187744321625',
    'roavvy:rib:Baby Blue:XS': 'gid://shopify/ProductVariant/48187744354393',
    'roavvy:rib:Baby Blue:S': 'gid://shopify/ProductVariant/48187744387161',
    'roavvy:rib:Baby Blue:M': 'gid://shopify/ProductVariant/48187744419929',
    'roavvy:rib:Baby Blue:L': 'gid://shopify/ProductVariant/48187744452697',
    'roavvy:rib:Baby Blue:XL': 'gid://shopify/ProductVariant/48187744485465',
    'roavvy:rib:Baby Blue:2XL': 'gid://shopify/ProductVariant/48187744518233',
    'roavvy:rib:Pink:XS': 'gid://shopify/ProductVariant/48187744551001',
    'roavvy:rib:Pink:S': 'gid://shopify/ProductVariant/48187744583769',
    'roavvy:rib:Pink:M': 'gid://shopify/ProductVariant/48187744616537',
    'roavvy:rib:Pink:L': 'gid://shopify/ProductVariant/48187744649305',
    'roavvy:rib:Pink:XL': 'gid://shopify/ProductVariant/48187744682073',
    'roavvy:rib:Pink:2XL': 'gid://shopify/ProductVariant/48187744714841',
    'roavvy:rib:Athletic Heather:XS': 'gid://shopify/ProductVariant/48187744747609',
    'roavvy:rib:Athletic Heather:S': 'gid://shopify/ProductVariant/48187744780377',
    'roavvy:rib:Athletic Heather:M': 'gid://shopify/ProductVariant/48187744813145',
    'roavvy:rib:Athletic Heather:L': 'gid://shopify/ProductVariant/48187744845913',
    'roavvy:rib:Athletic Heather:XL': 'gid://shopify/ProductVariant/48187744878681',
    'roavvy:rib:Athletic Heather:2XL': 'gid://shopify/ProductVariant/48187744911449',
  },
  // z8utts-zq.myshopify.com product gid://shopify/Product/15571049611451 (M253).
  prod: {
    'roavvy:rib:Black:XS': 'gid://shopify/ProductVariant/68607122374843',
    'roavvy:rib:Black:S': 'gid://shopify/ProductVariant/68607122407611',
    'roavvy:rib:Black:M': 'gid://shopify/ProductVariant/68607122440379',
    'roavvy:rib:Black:L': 'gid://shopify/ProductVariant/68607122473147',
    'roavvy:rib:Black:XL': 'gid://shopify/ProductVariant/68607122505915',
    'roavvy:rib:Black:2XL': 'gid://shopify/ProductVariant/68607122538683',
    'roavvy:rib:White:XS': 'gid://shopify/ProductVariant/68607122571451',
    'roavvy:rib:White:S': 'gid://shopify/ProductVariant/68607122604219',
    'roavvy:rib:White:M': 'gid://shopify/ProductVariant/68607122636987',
    'roavvy:rib:White:L': 'gid://shopify/ProductVariant/68607122669755',
    'roavvy:rib:White:XL': 'gid://shopify/ProductVariant/68607122702523',
    'roavvy:rib:White:2XL': 'gid://shopify/ProductVariant/68607122735291',
    'roavvy:rib:Navy:XS': 'gid://shopify/ProductVariant/68607122768059',
    'roavvy:rib:Navy:S': 'gid://shopify/ProductVariant/68607122800827',
    'roavvy:rib:Navy:M': 'gid://shopify/ProductVariant/68607122833595',
    'roavvy:rib:Navy:L': 'gid://shopify/ProductVariant/68607122866363',
    'roavvy:rib:Navy:XL': 'gid://shopify/ProductVariant/68607122899131',
    'roavvy:rib:Navy:2XL': 'gid://shopify/ProductVariant/68607122931899',
    'roavvy:rib:Baby Blue:XS': 'gid://shopify/ProductVariant/68607122964667',
    'roavvy:rib:Baby Blue:S': 'gid://shopify/ProductVariant/68607122997435',
    'roavvy:rib:Baby Blue:M': 'gid://shopify/ProductVariant/68607123030203',
    'roavvy:rib:Baby Blue:L': 'gid://shopify/ProductVariant/68607123062971',
    'roavvy:rib:Baby Blue:XL': 'gid://shopify/ProductVariant/68607123095739',
    'roavvy:rib:Baby Blue:2XL': 'gid://shopify/ProductVariant/68607123128507',
    'roavvy:rib:Pink:XS': 'gid://shopify/ProductVariant/68607123161275',
    'roavvy:rib:Pink:S': 'gid://shopify/ProductVariant/68607123194043',
    'roavvy:rib:Pink:M': 'gid://shopify/ProductVariant/68607123226811',
    'roavvy:rib:Pink:L': 'gid://shopify/ProductVariant/68607123259579',
    'roavvy:rib:Pink:XL': 'gid://shopify/ProductVariant/68607123292347',
    'roavvy:rib:Pink:2XL': 'gid://shopify/ProductVariant/68607123325115',
    'roavvy:rib:Athletic Heather:XS': 'gid://shopify/ProductVariant/68607123357883',
    'roavvy:rib:Athletic Heather:S': 'gid://shopify/ProductVariant/68607123390651',
    'roavvy:rib:Athletic Heather:M': 'gid://shopify/ProductVariant/68607123423419',
    'roavvy:rib:Athletic Heather:L': 'gid://shopify/ProductVariant/68607123456187',
    'roavvy:rib:Athletic Heather:XL': 'gid://shopify/ProductVariant/68607123488955',
    'roavvy:rib:Athletic Heather:2XL': 'gid://shopify/ProductVariant/68607123521723',
  },
};
