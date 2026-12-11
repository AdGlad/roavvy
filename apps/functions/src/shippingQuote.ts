// M270: where can a shirt be shipped, for how much, and how fast.
//
// Two live sources, so nothing here needs editing when the store changes:
//  - the store's countries: Shopify Storefront `localization.availableCountries`
//    (follows Markets in Shopify admin);
//  - Printful's shipping quote per garment (`POST /shipping/rates`), which also
//    says when a product can't go to a country at all (e.g. the racerback tank
//    to Ukraine).

import {
  Garment,
  RIB_PRINTFUL_VARIANT_IDS,
  TANK_PRINTFUL_VARIANT_IDS,
  ribKey,
  tankKey,
} from './garments';

export type GarmentQuote = {
  ships: boolean;
  /** Printful's standard rate for one item, e.g. "7.69". */
  rate: string | null;
  currency: string | null;
  minDays: number | null;
  maxDays: number | null;
};

export type ShippingQuote = {
  country: string;
  /** The store sells to this country (Shopify Markets). */
  sold: boolean;
  /** The country's checkout currency, when sold. */
  currency: string | null;
  /** Import duties or taxes may be charged on delivery. */
  dutiesMayApply: boolean;
  garments: Record<Garment, GarmentQuote>;
  /** Every country the store sells to (ISO alpha-2). */
  soldCountries: string[];
};

/** A representative Printful catalogue variant per garment (Black, M). */
export const QUOTE_VARIANTS: Record<Garment, number> = {
  tee: 4017, // Bella+Canvas 3001 Black / M
  tank: TANK_PRINTFUL_VARIANT_IDS[tankKey('Black', 'M')],
  rib: RIB_PRINTFUL_VARIANT_IDS[ribKey('Black', 'M')],
};

/** Printful needs a state for these countries; any valid one gives the rate. */
const DEFAULT_STATES: Record<string, string> = {
  US: 'NY',
  CA: 'ON',
  AU: 'NSW',
  JP: '13',
  BR: 'SP',
  MX: 'CMX',
  IN: 'MH',
  AE: 'DU',
};

const EU = [
  'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU',
  'IE', 'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK', 'SI', 'ES',
  'SE',
];

/**
 * Destinations Printful serves from a facility inside the same customs area
 * (or where low-value imports aren't charged on delivery). Anywhere else, the
 * recipient may pay import duties or taxes on delivery.
 */
const NO_DUTY = new Set([...EU, 'GB', 'US', 'AU', 'NZ', 'CA', 'JP']);

export function dutiesMayApply(country: string): boolean {
  return !NO_DUTY.has(country);
}

/** Printful's `/shipping/rates` answer → our quote for one garment. */
export function parsePrintfulRates(json: unknown): GarmentQuote {
  const none: GarmentQuote = { ships: false, rate: null, currency: null, minDays: null, maxDays: null };
  const j = json as { code?: number; result?: unknown };
  if (j?.code !== 200 || !Array.isArray(j.result) || j.result.length === 0) return none;
  type Rate = { id: string; rate: string; currency: string; minDeliveryDays?: number; maxDeliveryDays?: number };
  const rates = j.result as Rate[];
  const std = rates.find((r) => r.id === 'STANDARD') ?? rates[0];
  return {
    ships: true,
    rate: std.rate,
    currency: std.currency,
    minDays: std.minDeliveryDays ?? null,
    maxDays: std.maxDeliveryDays ?? null,
  };
}

/** Why [garment] can't be bought for [quote]'s country; null when it can. */
export function shippabilityError(quote: ShippingQuote, garment: Garment): string | null {
  if (!quote.sold) return `We don't ship to ${quote.country} yet.`;
  if (!quote.garments[garment].ships) return `This shirt can't be shipped to ${quote.country}.`;
  return null;
}

type Fetch = (url: string, init?: Record<string, unknown>) => Promise<{ ok: boolean; json(): Promise<unknown> }>;

export type QuoteDeps = {
  fetch: Fetch;
  storeDomain: string;
  storefrontToken: string;
  printfulKey: string;
  now?: () => number;
};

type StoreCountry = { isoCode: string; currency: { isoCode: string } };

const COUNTRIES_TTL = 60 * 60 * 1000; // 1 h
const RATES_TTL = 6 * 60 * 60 * 1000; // 6 h
let countriesCache: { at: number; list: StoreCountry[] } | null = null;
const ratesCache = new Map<string, { at: number; quote: GarmentQuote }>();

export function clearShippingCaches(): void {
  countriesCache = null;
  ratesCache.clear();
}

export async function storeCountries(d: QuoteDeps): Promise<StoreCountry[]> {
  const now = (d.now ?? Date.now)();
  if (countriesCache && now - countriesCache.at < COUNTRIES_TTL) return countriesCache.list;
  const res = await d.fetch(`https://${d.storeDomain}/api/2025-01/graphql.json`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Shopify-Storefront-Access-Token': d.storefrontToken,
    },
    body: JSON.stringify({
      query: '{ localization { availableCountries { isoCode currency { isoCode } } } }',
    }),
  });
  if (!res.ok) throw new Error('Shopify localization request failed');
  const j = (await res.json()) as { data?: { localization?: { availableCountries?: StoreCountry[] } } };
  const list = j.data?.localization?.availableCountries;
  if (!list) throw new Error('Shopify localization missing');
  countriesCache = { at: now, list };
  return list;
}

async function garmentQuote(d: QuoteDeps, country: string, garment: Garment, currency: string): Promise<GarmentQuote> {
  const now = (d.now ?? Date.now)();
  const key = `${country}:${garment}:${currency}`;
  const hit = ratesCache.get(key);
  if (hit && now - hit.at < RATES_TTL) return hit.quote;
  const state = DEFAULT_STATES[country];
  const res = await d.fetch('https://api.printful.com/shipping/rates', {
    method: 'POST',
    headers: { Authorization: `Bearer ${d.printfulKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      recipient: { country_code: country, ...(state ? { state_code: state } : {}) },
      items: [{ variant_id: QUOTE_VARIANTS[garment], quantity: 1 }],
      currency,
    }),
  });
  // Printful answers 400 with a message when a product can't go there.
  const quote = parsePrintfulRates(await res.json());
  ratesCache.set(key, { at: now, quote });
  return quote;
}

/** The full quote for [country]: store, then each garment from Printful. */
export async function shippingQuote(d: QuoteDeps, rawCountry: string): Promise<ShippingQuote> {
  const country = rawCountry.toUpperCase();
  const countries = await storeCountries(d);
  const entry = countries.find((c) => c.isoCode === country);
  const currency = entry?.currency.isoCode ?? countries[0]?.currency.isoCode ?? 'AUD';
  const garments = Object.fromEntries(
    await Promise.all(
      (Object.keys(QUOTE_VARIANTS) as Garment[]).map(
        async (g) => [g, await garmentQuote(d, country, g, currency)] as const,
      ),
    ),
  ) as Record<Garment, GarmentQuote>;
  return {
    country,
    sold: !!entry,
    currency: entry?.currency.isoCode ?? null,
    dutiesMayApply: dutiesMayApply(country),
    garments,
    soldCountries: countries.map((c) => c.isoCode),
  };
}
