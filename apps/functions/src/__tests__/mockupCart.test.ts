import { propagateMockupToCartItems, markCartItemsPurchased, CartItemsSource } from '../mockupCart';

function fakeUser(items: Array<{ merchConfigId: string }>, opts: { failGet?: boolean } = {}) {
  const updates: Array<{ index: number; data: Record<string, unknown> }> = [];
  const queries: Array<{ field: string; value: string }> = [];
  const user: CartItemsSource = {
    collection: () => ({
      where: (field, _op, value) => {
        queries.push({ field, value });
        return {
          get: async () => {
            if (opts.failGet) throw new Error('boom');
            return {
              docs: items
                .map((it, index) => ({ it, index }))
                .filter(({ it }) => it.merchConfigId === value)
                .map(({ index }) => ({
                  ref: { update: async (data: Record<string, unknown>) => { updates.push({ index, data }); } },
                })),
            };
          },
        };
      },
    }),
  };
  return { user, updates, queries };
}

describe('propagateMockupToCartItems', () => {
  const url = 'https://files.cdn.printful.com/mockup.png';

  it('sets frontMockupUrl on the cart item made from the config', async () => {
    const { user, updates, queries } = fakeUser([
      { merchConfigId: 'cfg-1' },
      { merchConfigId: 'cfg-2' },
    ]);
    const n = await propagateMockupToCartItems(user, 'cfg-1', url, 'ts');
    expect(n).toBe(1);
    expect(queries).toEqual([{ field: 'merchConfigId', value: 'cfg-1' }]);
    expect(updates).toEqual([{ index: 0, data: { frontMockupUrl: url, updatedAt: 'ts' } }]);
  });

  it('does nothing without a mockup URL (failed or timed-out task)', async () => {
    const { user, updates, queries } = fakeUser([{ merchConfigId: 'cfg-1' }]);
    expect(await propagateMockupToCartItems(user, 'cfg-1', null, 'ts')).toBe(0);
    expect(queries).toHaveLength(0);
    expect(updates).toHaveLength(0);
  });

  it('does nothing when the config has no parent user', async () => {
    expect(await propagateMockupToCartItems(null, 'cfg-1', url, 'ts')).toBe(0);
  });

  it('returns 0 when no cart item matches', async () => {
    const { user, updates } = fakeUser([{ merchConfigId: 'other' }]);
    expect(await propagateMockupToCartItems(user, 'cfg-1', url, 'ts')).toBe(0);
    expect(updates).toHaveLength(0);
  });

  it('never throws, so Printful does not retry the webhook', async () => {
    const warn = jest.spyOn(console, 'warn').mockImplementation(() => {});
    const { user } = fakeUser([{ merchConfigId: 'cfg-1' }], { failGet: true });
    await expect(propagateMockupToCartItems(user, 'cfg-1', url, 'ts')).resolves.toBe(0);
    warn.mockRestore();
  });
});

describe('markCartItemsPurchased', () => {
  it('marks the cart item made from the config as purchased', async () => {
    const { user, updates, queries } = fakeUser([
      { merchConfigId: 'cfg-1' },
      { merchConfigId: 'cfg-2' },
    ]);
    expect(await markCartItemsPurchased(user, 'cfg-1', '7716817993817', 'ts')).toBe(1);
    expect(queries).toEqual([{ field: 'merchConfigId', value: 'cfg-1' }]);
    expect(updates).toEqual([
      { index: 0, data: { status: 'purchased', shopifyOrderId: '7716817993817', updatedAt: 'ts' } },
    ]);
  });

  it('no parent user or no config: nothing', async () => {
    expect(await markCartItemsPurchased(null, 'cfg-1', '1', 'ts')).toBe(0);
    const { user, queries } = fakeUser([{ merchConfigId: 'cfg-1' }]);
    expect(await markCartItemsPurchased(user, '', '1', 'ts')).toBe(0);
    expect(queries).toHaveLength(0);
  });

  it('never throws, so the Printful order still goes ahead', async () => {
    const warn = jest.spyOn(console, 'warn').mockImplementation(() => {});
    const { user } = fakeUser([{ merchConfigId: 'cfg-1' }], { failGet: true });
    await expect(markCartItemsPurchased(user, 'cfg-1', '1', 'ts')).resolves.toBe(0);
    warn.mockRestore();
  });
});
