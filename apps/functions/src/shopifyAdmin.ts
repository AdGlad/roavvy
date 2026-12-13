// Shopify Admin API access for the backend (M273).
//
// Each environment's Dev Dashboard app ("Roavvy Dev" / "Roavvy Firebase") and
// its store belong to the same Shopify organisation, so the backend uses the
// client-credentials grant: client id + secret → an Admin token that lasts 24 h.
// No long-lived token is stored anywhere.

/** The Admin GraphQL API version the backend speaks. */
export const ADMIN_API_VERSION = '2026-10';

export type FetchLike = (
  url: string,
  init?: { method?: string; headers?: Record<string, string>; body?: string },
) => Promise<{ ok: boolean; status: number; json(): Promise<unknown> }>;

/** Runs one Admin GraphQL operation and returns its `data`. */
export type AdminGraphql = <T>(query: string, variables?: Record<string, unknown>) => Promise<T>;

type CachedToken = { key: string; token: string; expiresAt: number };
let cached: CachedToken | null = null;

/** Test hook: forget the cached token. */
export function resetAdminTokenCache(): void {
  cached = null;
}

/**
 * An Admin API token for [domain], cached until 5 minutes before it expires.
 * Throws when the store refuses the credentials.
 */
export async function adminAccessToken(
  fetch: FetchLike,
  domain: string,
  clientId: string,
  clientSecret: string,
  now: number = Date.now(),
): Promise<string> {
  const key = `${domain}|${clientId}`;
  if (cached && cached.key === key && cached.expiresAt > now) return cached.token;

  const body = new URLSearchParams({
    grant_type: 'client_credentials',
    client_id: clientId,
    client_secret: clientSecret,
  }).toString();
  const res = await fetch(`https://${domain}/admin/oauth/access_token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body,
  });
  if (!res.ok) throw new Error(`Shopify token request failed: HTTP ${res.status}`);
  const data = (await res.json()) as { access_token?: string; expires_in?: number };
  if (!data.access_token) throw new Error('Shopify token response had no access_token');

  const ttlMs = (data.expires_in ?? 3600) * 1000;
  cached = { key, token: data.access_token, expiresAt: now + ttlMs - 5 * 60 * 1000 };
  return data.access_token;
}

/** An [AdminGraphql] bound to one store and token. Throws on GraphQL errors. */
export function adminGraphql(fetch: FetchLike, domain: string, token: string): AdminGraphql {
  return async <T>(query: string, variables: Record<string, unknown> = {}) => {
    const res = await fetch(`https://${domain}/admin/api/${ADMIN_API_VERSION}/graphql.json`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Shopify-Access-Token': token },
      body: JSON.stringify({ query, variables }),
    });
    const json = (await res.json()) as { data?: T; errors?: unknown };
    if (!res.ok || json.errors) {
      throw new Error(`Shopify Admin GraphQL failed: HTTP ${res.status} ${JSON.stringify(json.errors ?? '')}`);
    }
    return json.data as T;
  };
}
