import {
  QUOTE_VARIANTS,
  QuoteDeps,
  clearShippingCaches,
  dutiesMayApply,
  parsePrintfulRates,
  shippabilityError,
  shippingQuote,
} from '../shippingQuote';

const STORE = [
  { isoCode: 'AU', currency: { isoCode: 'AUD' } },
  { isoCode: 'DE', currency: { isoCode: 'AUD' } },
  { isoCode: 'UA', currency: { isoCode: 'AUD' } },
];

const okRates = (rate: string) => ({
  code: 200,
  result: [
    { id: 'STANDARD', rate, currency: 'AUD', minDeliveryDays: 3, maxDeliveryDays: 6 },
    { id: 'PRINTFUL_FAST', rate: '19.21', currency: 'AUD' },
  ],
});

function deps(opts: { refuse?: (country: string, variant: number) => boolean } = {}) {
  const calls: string[] = [];
  const d: QuoteDeps = {
    storeDomain: 'store.example',
    storefrontToken: 't',
    printfulKey: 'k',
    fetch: async (url, init) => {
      calls.push(url);
      if (url.includes('graphql')) {
        return { ok: true, json: async () => ({ data: { localization: { availableCountries: STORE } } }) };
      }
      const body = JSON.parse(String(init?.body));
      const country = body.recipient.country_code;
      const variant = body.items[0].variant_id;
      if (opts.refuse?.(country, variant)) {
        return { ok: false, json: async () => ({ code: 400, result: 'This product ships to ... only' }) };
      }
      return { ok: true, json: async () => okRates(country === 'AU' ? '12.31' : '7.69') };
    },
  };
  return { d, calls };
}

beforeEach(() => clearShippingCaches());

describe('shippingQuote (M270)', () => {
  test('a country the store sells to: every garment, its rate and days', async () => {
    const { d } = deps();
    const q = await shippingQuote(d, 'de');
    expect(q.country).toBe('DE');
    expect(q.sold).toBe(true);
    expect(q.currency).toBe('AUD');
    expect(q.dutiesMayApply).toBe(false);
    expect(q.garments.tee).toEqual({ ships: true, rate: '7.69', currency: 'AUD', minDays: 3, maxDays: 6 });
    expect(q.garments.tank.ships).toBe(true);
    expect(q.soldCountries).toEqual(['AU', 'DE', 'UA']);
    expect(shippabilityError(q, 'tee')).toBeNull();
  });

  test('a country the store does not sell to', async () => {
    const { d } = deps();
    const q = await shippingQuote(d, 'ZA');
    expect(q.sold).toBe(false);
    expect(q.dutiesMayApply).toBe(true);
    expect(shippabilityError(q, 'tee')).toBe("We don't ship to ZA yet.");
  });

  test('a garment Printful cannot ship there (racerback to Ukraine)', async () => {
    const { d } = deps({ refuse: (c, v) => c === 'UA' && v === QUOTE_VARIANTS.tank });
    const q = await shippingQuote(d, 'UA');
    expect(q.sold).toBe(true);
    expect(q.garments.tee.ships).toBe(true);
    expect(q.garments.tank.ships).toBe(false);
    expect(shippabilityError(q, 'tank')).toBe("This shirt can't be shipped to UA.");
    expect(shippabilityError(q, 'tee')).toBeNull();
  });

  test('answers are cached: a second quote makes no calls', async () => {
    const { d, calls } = deps();
    await shippingQuote(d, 'AU');
    const n = calls.length;
    await shippingQuote(d, 'AU');
    expect(calls.length).toBe(n);
  });

  test('Printful rates: the standard rate, or not shippable', () => {
    expect(parsePrintfulRates(okRates('7.38')).rate).toBe('7.38');
    expect(parsePrintfulRates({ code: 400, result: 'no' }).ships).toBe(false);
    expect(parsePrintfulRates(null).ships).toBe(false);
  });

  test('duties may apply outside the EU, UK, US, AU, NZ, CA, JP', () => {
    for (const c of ['DE', 'FR', 'GB', 'US', 'AU', 'NZ', 'CA', 'JP']) expect(dutiesMayApply(c)).toBe(false);
    for (const c of ['CH', 'NO', 'IS', 'BR', 'ZA', 'MX']) expect(dutiesMayApply(c)).toBe(true);
  });
});
