// Storefront API auth headers.
//
// Prod uses a private token from the Shopify Headless channel ("Roavvy
// Headless"), so the tees can be sold through the app while being unlisted
// from the Online Store website. Private tokens (shpat_…) go in
// Shopify-Storefront-Private-Token and should carry the buyer's IP so
// Shopify's bot protection and rate limits apply per shopper, not to our
// server. Public tokens keep the classic X-Shopify-Storefront-Access-Token.

export function isPrivateStorefrontToken(token: string): boolean {
  return token.startsWith('shpat_');
}

export function storefrontHeaders(token: string, buyerIp?: string): Record<string, string> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (isPrivateStorefrontToken(token)) {
    headers['Shopify-Storefront-Private-Token'] = token;
    if (buyerIp) headers['Shopify-Storefront-Buyer-IP'] = buyerIp;
  } else {
    headers['X-Shopify-Storefront-Access-Token'] = token;
  }
  return headers;
}
