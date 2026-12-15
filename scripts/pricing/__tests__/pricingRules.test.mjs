// Run: node --test scripts/pricing/__tests__/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';

import { bandOf, checkRow, costOf, floorFor, loadPricing, margin, minimumPrice, priceFor, tidyUp, tierOutliers } from '../pricingRules.mjs';

const pricing = loadPricing();

test('tidyUp ladder (same examples as pricing.test.ts)', () => {
  assert.equal(tidyUp(33.38), 34.99);
  assert.equal(tidyUp(42.73), 44.99);
  assert.equal(tidyUp(49.93), 49.99);
  assert.equal(tidyUp(50.0), 54.99);
});

test('minimums', () => {
  assert.equal(minimumPrice(26.7, pricing.rule), 49.99);
  assert.equal(minimumPrice(18.45, pricing.rule), 39.99);
  assert.equal(minimumPrice(22.85, pricing.rule), 44.99);
});

test('margin floors to the cent', () => {
  assert.equal(margin(39.99, 22.85, pricing.rule), 13.39);
  assert.equal(margin(49.99, 26.7, pricing.rule), 18.87);
});

test('priceFor and bands', () => {
  assert.equal(bandOf(pricing, 'tee', 'M'), 'S-XL');
  assert.equal(bandOf(pricing, 'tee', 'XS'), null);
  assert.equal(priceFor(pricing, 'tee', 'M', 'one'), '39.99');
  assert.equal(priceFor(pricing, 'rib', '2XL', 'both'), '64.99');
});

test('costOf adds the label only for one side', () => {
  const tee = { base: 17.85, secondSide: 8.85, label: 5.0 };
  assert.equal(costOf(tee, 'one'), 22.85);
  assert.equal(costOf(tee, 'both'), 26.7);
});

test('the one-side tee passes only through its documented exception', () => {
  assert.deepEqual(floorFor(pricing, 'tee', 'one'), { floor: 13, exception: '13.00 until M302' });
  const r = checkRow(pricing, { garment: 'tee', size: 'M', sides: 'one', cost: 22.85 });
  assert.equal(r.ok, true);
  assert.equal(r.exception, '13.00 until M302');
  // Without the exception the same price fails.
  const strict = { ...pricing, rule: { ...pricing.rule, exceptions: {} } };
  assert.equal(checkRow(strict, { garment: 'tee', size: 'M', sides: 'one', cost: 22.85 }).ok, false);
});

test('a Printful price rise fails the check', () => {
  const r = checkRow(pricing, { garment: 'tank', size: 'M', sides: 'both', cost: 32 });
  assert.equal(r.ok, false);
  assert.match(r.why, /below minimum 54.99/);
});

test('tierOutliers finds a colour off its band tier', () => {
  const out = tierOutliers([
    { colour: 'Black', size: 'S', band: 'S-XL', base: 17.85 },
    { colour: 'White', size: 'S', band: 'S-XL', base: 17.85 },
    { colour: 'Red', size: 'S', band: 'S-XL', base: 19.0 },
    { colour: 'Black', size: '2XL', band: '2XL', base: 20.2 },
  ]);
  assert.equal(out.length, 1);
  assert.equal(out[0].colour, 'Red');
  assert.equal(out[0].expected, 17.85);
});
