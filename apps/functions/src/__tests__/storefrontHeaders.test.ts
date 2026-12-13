import { isPrivateStorefrontToken, storefrontHeaders } from '../storefrontHeaders';

describe('storefrontHeaders', () => {
  it('sends a Headless private token in the private header with the buyer IP', () => {
    const h = storefrontHeaders('shpat_abc', '203.0.113.7');
    expect(h['Shopify-Storefront-Private-Token']).toBe('shpat_abc');
    expect(h['Shopify-Storefront-Buyer-IP']).toBe('203.0.113.7');
    expect(h['X-Shopify-Storefront-Access-Token']).toBeUndefined();
    expect(h['Content-Type']).toBe('application/json');
  });

  it('omits the buyer IP header when the IP is unknown', () => {
    expect(storefrontHeaders('shpat_abc')).not.toHaveProperty('Shopify-Storefront-Buyer-IP');
  });

  it('keeps the classic header for public tokens', () => {
    const h = storefrontHeaders('c7510publictoken', '203.0.113.7');
    expect(h['X-Shopify-Storefront-Access-Token']).toBe('c7510publictoken');
    expect(h).not.toHaveProperty('Shopify-Storefront-Private-Token');
    expect(h).not.toHaveProperty('Shopify-Storefront-Buyer-IP');
  });

  it('recognises private tokens by prefix', () => {
    expect(isPrivateStorefrontToken('shpat_x')).toBe(true);
    expect(isPrivateStorefrontToken('abc')).toBe(false);
  });
});
