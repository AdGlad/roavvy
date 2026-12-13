import {
  ADMIN_API_VERSION,
  FetchLike,
  adminAccessToken,
  adminGraphql,
  resetAdminTokenCache,
} from '../shopifyAdmin';

// M273: Admin API access via the client-credentials grant (24 h tokens).

type Req = { url: string; init?: { method?: string; headers?: Record<string, string>; body?: string } };

function fakeFetch(responses: Array<{ status?: number; body: unknown }>) {
  const reqs: Req[] = [];
  const f: FetchLike = async (url, init) => {
    reqs.push({ url, init });
    const r = responses[Math.min(reqs.length - 1, responses.length - 1)];
    const status = r.status ?? 200;
    return { ok: status < 300, status, json: async () => r.body };
  };
  return { f, reqs };
}

beforeEach(() => resetAdminTokenCache());

describe('adminAccessToken', () => {
  it('requests a client-credentials token from the store', async () => {
    const { f, reqs } = fakeFetch([{ body: { access_token: 'tok', expires_in: 86399 } }]);
    expect(await adminAccessToken(f, 'roavvy-dev.myshopify.com', 'cid', 'sec', 0)).toBe('tok');
    expect(reqs[0].url).toBe('https://roavvy-dev.myshopify.com/admin/oauth/access_token');
    const form = new URLSearchParams(reqs[0].init?.body);
    expect(form.get('grant_type')).toBe('client_credentials');
    expect(form.get('client_id')).toBe('cid');
    expect(form.get('client_secret')).toBe('sec');
  });

  it('caches until 5 minutes before expiry', async () => {
    const { f, reqs } = fakeFetch([
      { body: { access_token: 'a', expires_in: 3600 } },
      { body: { access_token: 'b', expires_in: 3600 } },
    ]);
    expect(await adminAccessToken(f, 'd', 'c', 's', 0)).toBe('a');
    expect(await adminAccessToken(f, 'd', 'c', 's', 54 * 60 * 1000)).toBe('a');
    expect(await adminAccessToken(f, 'd', 'c', 's', 56 * 60 * 1000)).toBe('b');
    expect(reqs).toHaveLength(2);
  });

  it('throws when the store refuses', async () => {
    const { f } = fakeFetch([{ status: 400, body: {} }]);
    await expect(adminAccessToken(f, 'd', 'c', 's')).rejects.toThrow('HTTP 400');
  });
});

describe('adminGraphql', () => {
  it('posts to the versioned endpoint with the token', async () => {
    const { f, reqs } = fakeFetch([{ body: { data: { ok: 1 } } }]);
    expect(await adminGraphql(f, 'd.myshopify.com', 'tok')<{ ok: number }>('query { ok }')).toEqual({ ok: 1 });
    expect(reqs[0].url).toBe(`https://d.myshopify.com/admin/api/${ADMIN_API_VERSION}/graphql.json`);
    expect(reqs[0].init?.headers?.['X-Shopify-Access-Token']).toBe('tok');
  });

  it('throws on GraphQL errors', async () => {
    const { f } = fakeFetch([{ body: { errors: [{ message: 'Access denied' }] } }]);
    await expect(adminGraphql(f, 'd', 't')('query { x }')).rejects.toThrow('Access denied');
  });
});
