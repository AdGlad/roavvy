// Run: node --test scripts/shopify/__tests__/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  ITEM_GRAMS,
  MAX_ITEMS,
  buildMethodDefinitions,
  buildTiers,
  buildZoneReplacementInput,
  checkRates,
  currentRateFor,
  isApparelTitle,
  isMarkFreeTitle,
  mergeZoneQuotes,
  methodMatchesWeight,
  parseStandardRate,
  rateDips,
  rateName,
  toGrams,
  zoneCountries,
} from '../shippingTiers.mjs';

// Printful AUD quotes for AU, 2026-12-14: 10.89 + 1.90 per extra item.
const AU = Array.from({ length: 10 }, (_, i) => Math.round((10.89 + 1.9 * i) * 100) / 100);

/** Every tier whose conditions match [grams], using Shopify's inclusive operators. */
function matching(methods, grams) {
  return methods.filter((m) =>
    m.weightConditionsToCreate.every((c) =>
      c.operator === 'GREATER_THAN_OR_EQUAL_TO' ? grams >= c.criteria.value : grams <= c.criteria.value,
    ),
  );
}

test('buildTiers: ten contiguous tiers, 200 g per item, last open-ended', () => {
  const tiers = buildTiers(AU);
  assert.equal(tiers.length, MAX_ITEMS);
  assert.deepEqual(tiers[0], { items: 1, minGrams: 0, maxGrams: 200, amount: 10.89, openEnded: false });
  assert.deepEqual(tiers[1], { items: 2, minGrams: 201, maxGrams: 400, amount: 12.79, openEnded: false });
  assert.deepEqual(tiers[8], { items: 9, minGrams: 1601, maxGrams: 1800, amount: 26.09, openEnded: false });
  assert.deepEqual(tiers[9], { items: 10, minGrams: 1801, maxGrams: null, amount: 27.99, openEnded: true });
  for (let i = 1; i < tiers.length; i++) assert.equal(tiers[i].minGrams, tiers[i - 1].maxGrams + 1);
});

test('buildMethodDefinitions: exactly one tier matches every item count', () => {
  const methods = buildMethodDefinitions({ rates: AU, minDays: 4, maxDays: 7 }, 'AUD');
  assert.equal(methods.length, 10);
  for (let n = 1; n <= 25; n++) {
    const hits = matching(methods, n * ITEM_GRAMS);
    assert.equal(hits.length, 1, `${n} items`);
    assert.equal(hits[0].rateDefinition.price.amount, AU[Math.min(n, 10) - 1].toFixed(2));
  }
  // Odd weights in between still land in exactly one tier.
  for (const g of [0, 1, 199, 201, 399, 1799, 1801, 5000]) assert.equal(matching(methods, g).length, 1, `${g} g`);
});

test('buildMethodDefinitions: Shopify input shape', () => {
  const [first, second, , , , , , , , last] = buildMethodDefinitions({ rates: AU, minDays: 4, maxDays: 7 }, 'AUD');
  assert.deepEqual(first, {
    name: 'Standard (4–7 business days)',
    active: true,
    rateDefinition: { price: { amount: '10.89', currencyCode: 'AUD' } },
    weightConditionsToCreate: [{ criteria: { unit: 'GRAMS', value: 200 }, operator: 'LESS_THAN_OR_EQUAL_TO' }],
  });
  assert.deepEqual(second.weightConditionsToCreate, [
    { criteria: { unit: 'GRAMS', value: 201 }, operator: 'GREATER_THAN_OR_EQUAL_TO' },
    { criteria: { unit: 'GRAMS', value: 400 }, operator: 'LESS_THAN_OR_EQUAL_TO' },
  ]);
  assert.deepEqual(last.weightConditionsToCreate, [
    { criteria: { unit: 'GRAMS', value: 1801 }, operator: 'GREATER_THAN_OR_EQUAL_TO' },
  ]);
  assert.equal(last.rateDefinition.price.amount, '27.99');
  assert.throws(() => buildMethodDefinitions({ rates: AU }, ''), /currencyCode/);
});

test('rateName shows the delivery window', () => {
  assert.equal(rateName(4, 7), 'Standard (4–7 business days)');
  assert.equal(rateName(5, 5), 'Standard (5 business days)');
  assert.equal(rateName(1, 1), 'Standard (1 business day)');
  assert.equal(rateName(null, 8), 'Standard (8 business days)');
  assert.equal(rateName(null, null), 'Standard');
});

test('checkRates rejects bad input', () => {
  assert.throws(() => checkRates(AU.slice(0, 9)), /expected 10/);
  assert.throws(() => checkRates([0, ...AU.slice(1)]), /rate for 1 item/);
  assert.doesNotThrow(() => checkRates([...AU.slice(0, 9), 1]));
  assert.doesNotThrow(() => checkRates(AU));
});

test('mergeZoneQuotes: highest rate per count, widest window, flags mixed zones', () => {
  const nz = AU.map((r) => r + 2);
  const one = mergeZoneQuotes({ AU: { rates: AU, minDays: 4, maxDays: 7 } });
  assert.deepEqual(one.rates, AU);
  assert.equal(one.mixed, false);
  const both = mergeZoneQuotes({
    AU: { rates: AU, minDays: 4, maxDays: 7 },
    NZ: { rates: nz, minDays: 5, maxDays: 10 },
  });
  assert.deepEqual(both.rates, nz);
  assert.equal(both.minDays, 4);
  assert.equal(both.maxDays, 10);
  assert.equal(both.mixed, true);
  assert.deepEqual(both.countries, ['AU', 'NZ']);
});

test('parseStandardRate picks STANDARD', () => {
  const json = {
    code: 200,
    result: [
      { id: 'EXPRESS', rate: '30.00', currency: 'AUD' },
      { id: 'STANDARD', rate: '10.89', currency: 'AUD', minDeliveryDays: 4, maxDeliveryDays: 7 },
    ],
  };
  assert.deepEqual(parseStandardRate(json), { amount: 10.89, currency: 'AUD', minDays: 4, maxDays: 7 });
  assert.equal(parseStandardRate({ code: 400, result: 'no' }), null);
  assert.equal(parseStandardRate({ code: 200, result: [{ id: 'EXPRESS', rate: '1' }] }), null);
});

test('buildZoneReplacementInput deletes the old methods and creates the tiers', () => {
  const methods = buildMethodDefinitions({ rates: AU, minDays: 4, maxDays: 7 }, 'AUD');
  const input = buildZoneReplacementInput({
    locationGroupId: 'gid://shopify/DeliveryLocationGroup/1',
    zones: [{ zoneId: 'gid://shopify/DeliveryZone/9', oldMethodIds: ['gid://shopify/DeliveryMethodDefinition/5'], methods }],
  });
  assert.deepEqual(input.methodDefinitionsToDelete, ['gid://shopify/DeliveryMethodDefinition/5']);
  assert.equal(input.locationGroupsToUpdate[0].id, 'gid://shopify/DeliveryLocationGroup/1');
  assert.equal(input.locationGroupsToUpdate[0].zonesToUpdate[0].id, 'gid://shopify/DeliveryZone/9');
  assert.equal(input.locationGroupsToUpdate[0].zonesToUpdate[0].methodDefinitionsToCreate.length, 10);
});

test('currentRateFor reads flat and weight-based Shopify methods', () => {
  const flat = [{ name: 'Standard', active: true, rateProvider: { price: { amount: '12.14', currencyCode: 'AUD' } }, methodConditions: [] }];
  assert.deepEqual(currentRateFor(flat, 600), { amount: 12.14, currencyCode: 'AUD', name: 'Standard' });

  const tiered = [
    {
      name: 'Light', active: true, rateProvider: { price: { amount: '5.00', currencyCode: 'AUD' } },
      methodConditions: [{ field: 'TOTAL_WEIGHT', operator: 'LESS_THAN_OR_EQUAL_TO', conditionCriteria: { unit: 'KILOGRAMS', value: 0.5 } }],
    },
    {
      name: 'Heavy', active: true, rateProvider: { price: { amount: '9.00', currencyCode: 'AUD' } },
      methodConditions: [{ field: 'TOTAL_WEIGHT', operator: 'GREATER_THAN_OR_EQUAL_TO', conditionCriteria: { unit: 'KILOGRAMS', value: 0.501 } }],
    },
    { name: 'Off', active: false, rateProvider: { price: { amount: '1.00', currencyCode: 'AUD' } }, methodConditions: [] },
  ];
  assert.equal(currentRateFor(tiered, 400).name, 'Light');
  assert.equal(currentRateFor(tiered, 600).name, 'Heavy');
  assert.equal(currentRateFor([], 200), null);
  assert.equal(methodMatchesWeight(tiered[0], 500), true);
  assert.equal(toGrams({ unit: 'POUNDS', value: 1 }).toFixed(2), '453.59');
});

test('zoneCountries skips rest of world', () => {
  const zone = {
    countries: [
      { code: { countryCode: 'AU', restOfWorld: false } },
      { code: { countryCode: null, restOfWorld: true } },
    ],
  };
  assert.deepEqual(zoneCountries(zone), ['AU']);
});

test('product classification', () => {
  assert.equal(isApparelTitle('Roavvy Travel Tee'), true);
  assert.equal(isApparelTitle('Unisex T-Shirt'), true);
  assert.equal(isApparelTitle("Women's Racerback Tank"), true);
  assert.equal(isApparelTitle('Micro-Rib Tank Top'), true);
  assert.equal(isApparelTitle('World Map Poster'), false);
  assert.equal(isApparelTitle('Mark-free upgrade'), false);
  assert.equal(isMarkFreeTitle('Mark-free upgrade'), true);
});

test('a rate that dips (AU 10 items cheaper than 9) is kept per tier; the open tier takes the highest', () => {
  // Printful AU 2026-12-14: 9 items A$26.09, 10 items A$24.39.
  const dip = [...AU.slice(0, 9), 24.39];
  assert.deepEqual(rateDips(dip), [{ items: 10, amount: 24.39, previous: 26.09 }]);
  assert.deepEqual(rateDips(AU), []);
  const tiers = buildTiers(dip);
  assert.equal(tiers[8].amount, 26.09);
  assert.equal(tiers[9].amount, 26.09);
  assert.equal(tiers[9].openEnded, true);
});
