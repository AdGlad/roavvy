import {
  cancelShopifySyncDuplicate,
  isShopifySyncDuplicate,
} from '../printfulOrder';

// M250: Printful's Shopify integration imported every tee order a second time,
// with the synced product's placeholder art. The safety net cancels that copy.

const synced = { sync_variant_id: 5240667251 };

describe('isShopifySyncDuplicate', () => {
  it('a cancellable order made from synced variants is a duplicate', () => {
    expect(isShopifySyncDuplicate({ id: 1, status: 'draft', items: [synced] }, 2)).toBe(true);
    expect(isShopifySyncDuplicate({ id: 1, status: 'pending', items: [synced] }, 2)).toBe(true);
  });

  it('never our own order', () => {
    expect(isShopifySyncDuplicate({ id: 2, status: 'draft', items: [synced] }, 2)).toBe(false);
  });

  it('never an order already in production or done', () => {
    for (const status of ['inprocess', 'fulfilled', 'partial', 'archived', 'canceled']) {
      expect(isShopifySyncDuplicate({ id: 1, status, items: [synced] }, 2)).toBe(false);
    }
  });

  it('never an API order (no synced variants)', () => {
    expect(
      isShopifySyncDuplicate({ id: 1, status: 'draft', items: [{ sync_variant_id: null }] }, 2),
    ).toBe(false);
    expect(isShopifySyncDuplicate({ id: 1, status: 'draft', items: [] }, 2)).toBe(false);
  });
});

describe('cancelShopifySyncDuplicate', () => {
  function fakeFetch(get: { status: number; body?: unknown }, delOk = true) {
    const calls: Array<{ url: string; method: string }> = [];
    const fn = (async (url: string, init?: { method?: string }) => {
      const method = init?.method ?? 'GET';
      calls.push({ url, method });
      if (method === 'DELETE') return { ok: delOk, status: delOk ? 200 : 400 };
      return {
        ok: get.status >= 200 && get.status < 300,
        status: get.status,
        json: async () => get.body,
      };
    }) as unknown as typeof fetch;
    return { fn, calls };
  }

  it('looks the copy up by the Shopify order number and cancels it', async () => {
    const { fn, calls } = fakeFetch({
      status: 200,
      body: { result: { id: 164103333, status: 'draft', items: [synced] } },
    });
    expect(await cancelShopifySyncDuplicate(fn, 'k', '1025', 164103338)).toBe('cancelled');
    expect(calls).toEqual([
      { url: 'https://api.printful.com/orders/@1025', method: 'GET' },
      { url: 'https://api.printful.com/orders/164103333', method: 'DELETE' },
    ]);
  });

  it('nothing imported: no cancel', async () => {
    const { fn, calls } = fakeFetch({ status: 404 });
    expect(await cancelShopifySyncDuplicate(fn, 'k', '1027', 1)).toBe('none');
    expect(calls).toHaveLength(1);
  });

  it('keeps an order it must not touch', async () => {
    const { fn, calls } = fakeFetch({
      status: 200,
      body: { result: { id: 9, status: 'fulfilled', items: [synced] } },
    });
    expect(await cancelShopifySyncDuplicate(fn, 'k', '1027', 1)).toBe('kept');
    expect(calls).toHaveLength(1);
  });

  it('never throws', async () => {
    const fn = (async () => {
      throw new Error('network');
    }) as unknown as typeof fetch;
    expect(await cancelShopifySyncDuplicate(fn, 'k', '1027', 1)).toBe('error');
  });
});
