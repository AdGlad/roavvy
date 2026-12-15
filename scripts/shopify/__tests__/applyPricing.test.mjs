// Run: node --test scripts/shopify/__tests__/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';

import { loadPricing } from '../../pricing/pricingRules.mjs';
import {
  BOTH,
  ONE,
  buildVariantMap,
  incompleteCells,
  planIsEmpty,
  planProduct,
  updateInputs,
  variantKey,
} from '../applyPricing.mjs';

const pricing = loadPricing();
let n = 0;

function variant(colour, size, { print, price = '29.99', sku = 'SKU1', grams = 200, tracked = false, ship = true } = {}) {
  n++;
  return {
    id: `gid://shopify/ProductVariant/${n}`,
    title: `${colour} / ${size}`,
    price,
    sku,
    taxable: true,
    inventoryPolicy: 'DENY',
    selectedOptions: [
      { name: 'Color', value: colour },
      { name: 'Size', value: size },
      ...(print ? [{ name: 'Print', value: print }] : []),
    ],
    inventoryItem: { sku, tracked, requiresShipping: ship, measurement: { weight: { unit: 'GRAMS', value: grams } }, locations: ['gid://shopify/Location/1'] },
  };
}

const teeToday = () => ({
  id: 'gid://shopify/Product/1',
  title: 'Roavvy Travel Tee',
  options: [{ name: 'Color' }, { name: 'Size' }],
  variants: [variant('Black', 'S'), variant('Black', '2XL'), variant('White', 'M', { sku: null })],
});

test('variantKey: no Print value means the existing front-and-back variant', () => {
  assert.deepEqual(variantKey(variant('Black', 'S')), { colour: 'Black', colourOption: 'Color', size: 'S', sides: 'both' });
  assert.equal(variantKey(variant('Black', 'S', { print: ONE })).sides, 'one');
  assert.equal(variantKey(variant('Black', 'S', { print: BOTH })).sides, 'both');
});

test('a product without the option: add it, one One side per colour/size, all priced', () => {
  const plan = planProduct('tee', teeToday(), pricing);
  assert.equal(plan.addOption, true);
  assert.equal(plan.creates.length, 3);
  assert.deepEqual(plan.problems, []);
  const black2xl = plan.creates.find((c) => c.label === 'Black / 2XL / one');
  assert.equal(black2xl.input.price, '44.99');
  assert.deepEqual(black2xl.input.optionValues, [
    { optionName: 'Color', name: 'Black' },
    { optionName: 'Size', name: '2XL' },
    { optionName: 'Print', name: 'One side' },
  ]);
  assert.deepEqual(black2xl.input.inventoryItem, {
    sku: 'SKU1-1S',
    tracked: false,
    requiresShipping: true,
    measurement: { weight: { value: 200, unit: 'GRAMS' } },
  });
  assert.deepEqual(black2xl.input.inventoryQuantities, [{ locationId: 'gid://shopify/Location/1', availableQuantity: 0 }]);
  assert.equal(black2xl.input.inventoryPolicy, 'DENY');
  // No SKU on the sibling: none on the copy.
  assert.equal(plan.creates.find((c) => c.label === 'White / M / one').input.inventoryItem.sku, undefined);
  // Existing variants become front & back at the schedule price.
  assert.deepEqual(
    plan.priceUpdates.map((u) => [u.label, u.from, u.to]),
    [
      ['Black / S / both', '29.99', '49.99'],
      ['Black / 2XL / both', '29.99', '54.99'],
      ['White / M / both', '29.99', '49.99'],
    ],
  );
});

test('running again on an applied product changes nothing', () => {
  const p = {
    id: 'gid://shopify/Product/2',
    title: 'Roavvy Travel Tank',
    options: [{ name: 'Color' }, { name: 'Size' }, { name: 'Print' }],
    variants: [
      variant('Black', 'XS', { print: BOTH, price: '49.99' }),
      variant('Black', 'XS', { print: ONE, price: '39.99' }),
      variant('Black', '2XL', { print: BOTH, price: '54.99' }),
      variant('Black', '2XL', { print: ONE, price: '44.99' }),
    ],
  };
  const plan = planProduct('tank', p, pricing);
  assert.equal(planIsEmpty(plan), true, JSON.stringify(plan));
});

test('a One side variant with wrong settings is fixed, prices kept', () => {
  const p = {
    id: 'gid://shopify/Product/3',
    title: 'Roavvy Micro-Rib Tank',
    options: [{ name: 'Color' }, { name: 'Size' }, { name: 'Print' }],
    variants: [
      variant('Navy', 'M', { print: BOTH, price: '59.99' }),
      variant('Navy', 'M', { print: ONE, price: '45.00', grams: 0, tracked: true }),
    ],
  };
  const plan = planProduct('rib', p, pricing);
  assert.equal(plan.creates.length, 0);
  assert.equal(plan.priceUpdates.length, 1);
  assert.deepEqual(plan.settingsUpdates[0].issues, ['weight 0 g', 'inventory tracked']);
  const [u] = updateInputs(plan);
  assert.equal(u.price, '49.99');
  assert.equal(u.inventoryItem.tracked, false);
});

test('a size the schedule does not price is a problem, never a guess', () => {
  const p = { ...teeToday(), variants: [variant('Black', '3XL')] };
  const plan = planProduct('tee', p, pricing);
  assert.equal(plan.creates.length, 0);
  assert.match(plan.problems.join('\n'), /3XL: no both price/);
});

test('buildVariantMap and incompleteCells', () => {
  const both = variant('Black', 'S', { print: BOTH });
  const one = variant('Black', 'S', { print: ONE });
  const lone = variant('Red', 'M', { print: BOTH });
  const map = buildVariantMap({ tee: { variants: [both, one, lone] } }, 'roavvy-dev.myshopify.com', 't');
  assert.deepEqual(map.garments.tee.Black.S, { both: both.id, one: one.id });
  assert.equal(map.store, 'roavvy-dev.myshopify.com');
  assert.deepEqual(incompleteCells(map), ['tee Red/M']);
});
