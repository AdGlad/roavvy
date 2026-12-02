import { sanitizeTeeDesign, TEE_DESIGN_MAX_JSON } from '../teeDesign';

describe('M235 sanitizeTeeDesign', () => {
  const good = {
    v: 1,
    packId: 'torn-flag',
    countries: ['IS'],
    layout: { back: { zone: 'fullBack', scale: 1 }, mark: false },
    garmentHex: '#0E0E0E',
    garmentName: 'Black',
    size: 'XL',
    quantity: 1,
    title: 'Iceland · Torn Flag',
  };

  it('keeps a real teeDesign as plain data', () => {
    expect(sanitizeTeeDesign(good)).toEqual(good);
  });

  it('keeps a pair, in print order', () => {
    expect(sanitizeTeeDesign({ ...good, countries: ['GR', 'IT'] })?.countries).toEqual(['GR', 'IT']);
  });

  it('drops undefined and functions (a JSON round trip)', () => {
    const out = sanitizeTeeDesign({ ...good, extra: undefined, fn: () => 1 });
    expect(out).not.toHaveProperty('extra');
    expect(out).not.toHaveProperty('fn');
  });

  it.each([
    ['absent', undefined],
    ['null', null],
    ['a string', 'torn-flag'],
    ['an array', [good]],
    ['no countries', { ...good, countries: undefined }],
    ['three countries', { ...good, countries: ['GR', 'IT', 'FR'] }],
    ['a bad country code', { ...good, countries: ['Iceland'] }],
    ['too large', { ...good, title: 'x'.repeat(TEE_DESIGN_MAX_JSON) }],
  ])('ignores %s (the order is just not re-buyable)', (_label, value) => {
    expect(sanitizeTeeDesign(value)).toBeNull();
  });
});
