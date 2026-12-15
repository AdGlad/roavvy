import { margin, minimumPrice, PRICING, priceFor, sidesOf, sizeInBand, tidyUp } from '../pricing/pricing';

describe('tidyUp', () => {
  it.each([
    [33.38, 34.99],
    [42.73, 44.99],
    [49.93, 49.99],
    [49.99, 49.99],
    [50.0, 54.99],
    [0.01, 4.99],
    [5.0, 9.99],
  ])('%p → %p', (amount, tidy) => {
    expect(tidyUp(amount)).toBe(tidy);
  });
});

describe('minimumPrice', () => {
  it('front-and-back tee (A$17.85 + A$8.85) → A$49.99', () => {
    expect(minimumPrice(26.7)).toBe(49.99);
  });
  it('one-side tank (A$16.95 + A$1.50 inside label) → A$39.99', () => {
    expect(minimumPrice(18.45)).toBe(39.99);
  });
  it('one-side tee with the outside label (A$22.85) needs A$44.99 under the plain rule', () => {
    expect(minimumPrice(22.85)).toBe(44.99);
    // The documented exception (A$13 floor until M302) allows A$39.99.
    expect(minimumPrice(22.85, undefined, 13)).toBe(39.99);
  });
  it('front-and-back micro-rib 2XL (A$27.50 + A$9.25) → A$64.99', () => {
    expect(minimumPrice(36.75)).toBe(64.99);
  });
});

describe('margin', () => {
  it("matches the plan's table", () => {
    expect(margin(39.99, 22.85)).toBe(13.39); // tee one side, outside label
    expect(margin(49.99, 26.7)).toBe(18.87); // tee front & back
    expect(margin(39.99, 18.45)).toBe(18.23); // tank (plan rounds to 18.24) one side, inside label
    expect(margin(59.99, 33.75)).toBe(20.82); // rib front & back (plan rounds to 20.83)
  });
});

describe('priceFor', () => {
  it('reads the schedule by size band and sides', () => {
    expect(priceFor('tee', 'M', 'one')).toBe('39.99');
    expect(priceFor('tee', 'L', 'both')).toBe('49.99');
    expect(priceFor('tee', '2XL', 'one')).toBe('44.99');
    expect(priceFor('tee', '2XL', 'both')).toBe('54.99');
    expect(priceFor('tank', 'XS', 'one')).toBe('39.99');
    expect(priceFor('tank', '2XL', 'both')).toBe('54.99');
    expect(priceFor('rib', 'XL', 'one')).toBe('49.99');
    expect(priceFor('rib', '2XL', 'both')).toBe('64.99');
  });
  it('is null for a size the schedule does not offer', () => {
    expect(priceFor('tee', 'XS', 'one')).toBeNull();
    expect(priceFor('tee', '3XL', 'both')).toBeNull();
  });
  it('every schedule price is tidy and the ladder holds', () => {
    for (const g of Object.values(PRICING.garments)) {
      for (const p of Object.values(g.sizes)) {
        expect(tidyUp(Number(p.one))).toBe(Number(p.one));
        expect(tidyUp(Number(p.both))).toBe(Number(p.both));
        expect(Number(p.both) - Number(p.one)).toBeCloseTo(10, 2);
      }
    }
    expect(PRICING.markFree).toBe('5.00');
  });
});

describe('sizeInBand', () => {
  it('expands ranges', () => {
    expect(sizeInBand('S', 'S-XL')).toBe(true);
    expect(sizeInBand('XS', 'S-XL')).toBe(false);
    expect(sizeInBand('2XL', 'S-XL')).toBe(false);
    expect(sizeInBand('2XL', '2XL')).toBe(true);
  });
});

describe('sidesOf', () => {
  it('both only when front and back files exist; the label never counts', () => {
    expect(sidesOf({ frontPrintFileStoragePath: 'f.png', backPrintFileStoragePath: 'b.png' })).toBe('both');
    expect(sidesOf({ frontPrintFileStoragePath: 'f.png', backPrintFileStoragePath: null })).toBe('one');
    expect(sidesOf({ frontPrintFileStoragePath: null, backPrintFileStoragePath: 'b.png' })).toBe('one');
    expect(
      sidesOf({ frontPrintFileStoragePath: 'f.png', labelOutsidePrintFileStoragePath: 'label_files/x.png' } as never),
    ).toBe('one');
    expect(sidesOf({})).toBe('one');
  });
});
