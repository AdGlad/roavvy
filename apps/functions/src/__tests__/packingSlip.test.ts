import { PACKING_SLIP_ID_MAX, packingSlipOrderId } from '../printfulOrder';

// Printful rejected every prod order (14-digit Shopify ids made
// "ROAVVY-<id>" 21 characters; its limit is 20).

describe('packingSlipOrderId', () => {
  it('uses the short Shopify order number', () => {
    expect(packingSlipOrderId(1007, '19090122506427')).toBe('ROAVVY-1007');
  });

  it('a prod order id without an order number still fits', () => {
    const id = packingSlipOrderId(undefined, '19090122506427');
    expect(id.length).toBeLessThanOrEqual(PACKING_SLIP_ID_MAX);
    expect(id).toBe('19090122506427');
  });

  it('a dev-length id keeps the prefix', () => {
    expect(packingSlipOrderId(undefined, '7743569297497')).toBe('ROAVVY-7743569297497');
  });

  it('never exceeds the limit', () => {
    expect(packingSlipOrderId(undefined, '1'.repeat(40)).length).toBe(PACKING_SLIP_ID_MAX);
  });
});
