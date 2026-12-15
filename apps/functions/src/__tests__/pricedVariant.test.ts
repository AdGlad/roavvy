import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { tankKey, ribKey } from '../garments';
import {
  buildPriceTable,
  cellOf,
  knownCells,
  loadVariantMap,
  lowestBothPrice,
  missingCombinations,
  priceProbes,
  resolveCartVariant,
  VariantMap,
} from '../pricedVariant';

const TEE_BLACK_S = 'gid://shopify/ProductVariant/47577103466683';
const TEE_RED_2XL = 'gid://shopify/ProductVariant/47577104253115';

describe('cellOf', () => {
  it('resolves tee GIDs and tank/rib keys to garment, colour, size', () => {
    expect(cellOf(TEE_BLACK_S)).toEqual({ garment: 'tee', colour: 'Black', size: 'S' });
    expect(cellOf(TEE_RED_2XL)).toEqual({ garment: 'tee', colour: 'Red', size: '2XL' });
    expect(cellOf(tankKey('Heather Gray', 'XS'))).toEqual({ garment: 'tank', colour: 'Heather Gray', size: 'XS' });
    expect(cellOf(ribKey('Athletic Heather', '2XL'))).toEqual({ garment: 'rib', colour: 'Athletic Heather', size: '2XL' });
    expect(cellOf('gid://shopify/ProductVariant/47577104318651')).toBeNull(); // poster
  });
  it('knows every garment variant the functions sell', () => {
    const cells = knownCells();
    expect(cells.filter((c) => c.garment === 'tee')).toHaveLength(25);
    expect(cells.filter((c) => c.garment === 'tank')).toHaveLength(42);
    expect(cells.filter((c) => c.garment === 'rib')).toHaveLength(36);
  });
});

const MAP: VariantMap = {
  garments: {
    tee: { Black: { S: { one: 'gid://one', both: 'gid://both' } } },
    tank: { Black: { M: { both: 'gid://tank-both' } } },
  },
};

describe('resolveCartVariant', () => {
  const fallback = (id: string) => `existing:${id}`;

  it('picks the variant for the sides printed', () => {
    expect(resolveCartVariant(MAP, TEE_BLACK_S, 'one', fallback)).toBe('gid://one');
    expect(resolveCartVariant(MAP, TEE_BLACK_S, 'both', fallback)).toBe('gid://both');
  });

  it('falls back to the existing variant without a map, silently', () => {
    const warn = jest.fn();
    expect(resolveCartVariant(null, TEE_BLACK_S, 'one', fallback, warn)).toBe(`existing:${TEE_BLACK_S}`);
    expect(warn).not.toHaveBeenCalled();
  });

  it('falls back, with a warning, when the map lacks the combination', () => {
    const warn = jest.fn();
    expect(resolveCartVariant(MAP, tankKey('Black', 'M'), 'one', fallback, warn)).toBe(`existing:${tankKey('Black', 'M')}`);
    expect(warn).toHaveBeenCalledWith(expect.stringContaining('no one variant for tank Black/M'));
  });

  it('null only when neither exists', () => {
    expect(resolveCartVariant(null, 'gid://poster', 'one', () => null)).toBeNull();
  });
});

describe('loadVariantMap', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'variants-'));

  it('null (and a log) when the store has no map yet', () => {
    const warn = jest.fn();
    expect(loadVariantMap('prod', dir, warn)).toBeNull();
    expect(warn).toHaveBeenCalledWith(expect.stringContaining('no variants.prod.json'));
  });

  it('logs the combinations a map lacks', () => {
    fs.writeFileSync(path.join(dir, 'variants.dev.json'), JSON.stringify(MAP));
    const warn = jest.fn();
    expect(loadVariantMap('dev', dir, warn)).toEqual(MAP);
    expect(warn).toHaveBeenCalledWith(expect.stringMatching(/lacks \d+ combinations/));
  });

  it("the committed dev map covers every combination", () => {
    const warn = jest.fn();
    const map = loadVariantMap('dev', path.join(__dirname, '..', 'assets', 'shopify'), warn);
    expect(map).not.toBeNull();
    expect(missingCombinations(map!)).toEqual([]);
    expect(warn).not.toHaveBeenCalled();
  });
});

describe('the price table', () => {
  it('reads one colour per garment, every size, both sides', () => {
    const probes = priceProbes(MAP, (id) => `existing:${id}`);
    const tee = probes.filter((p) => p.garment === 'tee');
    expect(tee).toHaveLength(10); // 5 sizes × 2
    expect(tee.find((p) => p.size === 'S' && p.sides === 'one')!.gid).toBe('gid://one');
    // Without a priced variant both sides read the existing one.
    const xl = tee.filter((p) => p.size === 'XL');
    expect(xl.map((p) => p.gid)).toEqual([xl[0].gid, xl[0].gid]);
  });

  it('builds {currency, garments: {g: {one, both}}, markFree}', () => {
    const probes = [
      { garment: 'tee' as const, size: 'M', sides: 'one' as const, gid: 'a' },
      { garment: 'tee' as const, size: 'M', sides: 'both' as const, gid: 'b' },
      { garment: 'tee' as const, size: '2XL', sides: 'both' as const, gid: 'c' },
      { garment: 'rib' as const, size: 'M', sides: 'both' as const, gid: 'missing' },
    ];
    const prices = new Map([
      ['a', { amount: '39.99', currencyCode: 'AUD' }],
      ['b', { amount: '49.99', currencyCode: 'AUD' }],
      ['c', { amount: '54.99', currencyCode: 'AUD' }],
    ]);
    const table = buildPriceTable(probes, prices, { amount: '5.0', currencyCode: 'AUD' });
    expect(table).toEqual({
      currency: 'AUD',
      garments: { tee: { one: { M: '39.99' }, both: { M: '49.99', '2XL': '54.99' } } },
      markFree: '5.0',
    });
    expect(lowestBothPrice(table, 'tee')).toEqual({ amount: '49.99', currencyCode: 'AUD' });
    expect(lowestBothPrice(table, 'rib')).toBeNull();
  });
});
