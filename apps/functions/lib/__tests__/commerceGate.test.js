"use strict";
// M187 / ADR-180 — server-side commerce kill switch.
//
// createMerchCart and getMerchPrices must refuse with failed-precondition,
// before any network or Firestore work, unless COMMERCE_ENABLED is true.
Object.defineProperty(exports, "__esModule", { value: true });
const mockCollection = jest.fn();
jest.mock('firebase-admin/app', () => ({ initializeApp: jest.fn() }));
jest.mock('firebase-admin/firestore', () => ({
    getFirestore: jest.fn(() => ({ collection: mockCollection })),
    Timestamp: { now: jest.fn() },
}));
jest.mock('firebase-admin/storage', () => ({ getStorage: jest.fn() }));
jest.mock('firebase-functions/v2/https', () => ({
    onCall: jest.fn((a, b) => b ?? a),
    onRequest: jest.fn((a, b) => b ?? a),
    HttpsError: class HttpsError extends Error {
        code;
        constructor(code, message) {
            super(message);
            this.code = code;
        }
    },
}));
jest.mock('flag-icons/package.json', () => ({ name: 'flag-icons', version: '0.0.0-mock' }), { virtual: true });
jest.mock('fs');
jest.mock('../imageGen', () => ({ generateFlagGrid: jest.fn() }));
jest.mock('dotenv', () => ({ config: jest.fn() }));
jest.mock('../dailyChallenge', () => ({
    scheduleDailyChallenge: jest.fn(),
    getDailyChallenge: jest.fn(),
}));
const mockFetch = jest.fn();
global.fetch = mockFetch;
const commerceGate_1 = require("../commerceGate");
const index_1 = require("../index");
const call = (fn, data) => fn({ data, auth: { uid: 'u1' } });
describe('COMMERCE_ENABLED off', () => {
    beforeEach(() => {
        jest.clearAllMocks();
        process.env['COMMERCE_ENABLED'] = 'false';
    });
    test('assertCommerceEnabled throws failed-precondition', () => {
        expect(() => (0, commerceGate_1.assertCommerceEnabled)()).toThrow(expect.objectContaining({ code: 'failed-precondition' }));
    });
    test('getMerchPrices refuses before calling Shopify', async () => {
        await expect(call(index_1.getMerchPrices, { countryCode: 'GB' })).rejects
            .toMatchObject({ code: 'failed-precondition' });
        expect(mockFetch).not.toHaveBeenCalled();
    });
    test('createMerchCart refuses before any Firestore or network work', async () => {
        await expect(call(index_1.createMerchCart, { variantId: '1' })).rejects
            .toMatchObject({ code: 'failed-precondition' });
        expect(mockFetch).not.toHaveBeenCalled();
        expect(mockCollection).not.toHaveBeenCalled();
    });
});
/** feature_flags/commerce as Firestore returns it (undefined: missing). */
function flagDoc(data) {
    mockCollection.mockReturnValue({
        doc: () => ({ get: async () => ({ exists: data !== undefined, data: () => data }) }),
    });
}
describe('COMMERCE_ENABLED on', () => {
    beforeEach(() => {
        jest.clearAllMocks();
        process.env['COMMERCE_ENABLED'] = 'true';
        flagDoc({ enabled: true });
    });
    test('assertCommerceEnabled passes', () => {
        expect(() => (0, commerceGate_1.assertCommerceEnabled)()).not.toThrow();
    });
    test('getMerchPrices gets past the gate', async () => {
        // No storefront config in tests, so it fails later, with a different code.
        delete process.env['SHOPIFY_STOREFRONT_TOKEN'];
        await expect(call(index_1.getMerchPrices, { countryCode: 'GB' })).rejects
            .toMatchObject({ code: 'internal' });
    });
    test('on dev, getMerchPrices queries the dev tee and the mark-free add-on; poster price is null', async () => {
        process.env['GCLOUD_PROJECT'] = 'roavvy-dev';
        process.env['ROAVVY_ENV'] = 'dev';
        process.env['SHOPIFY_STOREFRONT_TOKEN'] = 'tok';
        process.env['SHOPIFY_STORE_DOMAIN'] = 'roavvy-dev.myshopify.com';
        const devTee = 'gid://shopify/ProductVariant/48028779249753';
        const devAddon = 'gid://shopify/ProductVariant/48056037834841';
        const devTank = 'gid://shopify/ProductVariant/48153454280793'; // M252: Black / M
        const money = { amount: '29.99', currencyCode: 'GBP' };
        const addonMoney = { amount: '5.0', currencyCode: 'GBP' };
        mockFetch.mockResolvedValueOnce({
            ok: true,
            json: async () => ({
                data: {
                    nodes: [
                        { id: devTee, price: money },
                        { id: devAddon, price: addonMoney },
                        { id: devTank, price: money },
                    ],
                },
            }),
        });
        try {
            const res = await call(index_1.getMerchPrices, { countryCode: 'GB' });
            expect(res).toEqual({
                tshirtPrice: money,
                posterPrice: null,
                markFreePrice: addonMoney,
                tankPrice: money,
                ribPrice: null,
            });
            const [url, init] = mockFetch.mock.calls[0];
            expect(url).toContain('roavvy-dev.myshopify.com');
            expect(JSON.parse(init.body).variables.ids).toEqual([devTee, devAddon, devTank, 'gid://shopify/ProductVariant/48187743830105']);
        }
        finally {
            for (const k of ['GCLOUD_PROJECT', 'ROAVVY_ENV', 'SHOPIFY_STOREFRONT_TOKEN', 'SHOPIFY_STORE_DOMAIN']) {
                delete process.env[k];
            }
        }
    });
    test('on prod, a poster missing from the storefront never fails the prices (M252)', async () => {
        process.env['GCLOUD_PROJECT'] = 'roavvy-prod';
        process.env['ROAVVY_ENV'] = 'prod';
        process.env['SHOPIFY_STOREFRONT_TOKEN'] = 'tok';
        process.env['SHOPIFY_STORE_DOMAIN'] = 'z8utts-zq.myshopify.com';
        const devTee = 'gid://shopify/ProductVariant/47577103466683'; // prod tee
        const devTank = 'gid://shopify/ProductVariant/68586358374587'; // prod tank Black / M
        const prodPoster = 'gid://shopify/ProductVariant/47577104318651';
        const money = { amount: '29.99', currencyCode: 'GBP' };
        mockFetch.mockResolvedValueOnce({
            ok: true,
            json: async () => ({
                data: {
                    nodes: [
                        { id: devTee, price: money },
                        null, // the poster: not on the storefront
                        { id: devTank, price: money },
                    ],
                },
            }),
        });
        try {
            const res = await call(index_1.getMerchPrices, { countryCode: 'GB' });
            expect(res).toEqual({
                tshirtPrice: money,
                posterPrice: null,
                markFreePrice: null, // prod sells no mark-free add-on yet
                tankPrice: money,
                ribPrice: null,
            });
            const [url, init] = mockFetch.mock.calls[0];
            expect(url).toContain('z8utts-zq.myshopify.com');
            expect(JSON.parse(init.body).variables.ids).toEqual([devTee, prodPoster, devTank, 'gid://shopify/ProductVariant/68607122440379']);
        }
        finally {
            for (const k of ['GCLOUD_PROJECT', 'ROAVVY_ENV', 'SHOPIFY_STOREFRONT_TOKEN', 'SHOPIFY_STORE_DOMAIN']) {
                delete process.env[k];
            }
        }
    });
});
describe('COMMERCE_ENABLED unset', () => {
    test('defaults to off', () => {
        delete process.env['COMMERCE_ENABLED'];
        expect(() => (0, commerceGate_1.assertCommerceEnabled)()).toThrow(expect.objectContaining({ code: 'failed-precondition' }));
    });
});
describe('M247 feature_flags/commerce', () => {
    beforeEach(() => {
        jest.clearAllMocks();
        process.env['COMMERCE_ENABLED'] = 'true';
    });
    test('isCommerceAllowed', () => {
        expect((0, commerceGate_1.isCommerceAllowed)(undefined, 'u1')).toBe(false);
        expect((0, commerceGate_1.isCommerceAllowed)({ enabled: true }, undefined)).toBe(true);
        expect((0, commerceGate_1.isCommerceAllowed)({ enabled: false, allowedUids: ['u1'] }, 'u1')).toBe(true);
        expect((0, commerceGate_1.isCommerceAllowed)({ enabled: false, allowedUids: ['u1'] }, 'u2')).toBe(false);
        expect((0, commerceGate_1.isCommerceAllowed)({ enabled: 'true', allowedUids: 'u1' }, 'u1')).toBe(false);
    });
    test('the listed account gets past the gate', async () => {
        flagDoc({ enabled: false, allowedUids: ['u1'] });
        await expect((0, commerceGate_1.assertCommerceAllowed)('u1')).resolves.toBeUndefined();
    });
    test('everyone else is refused, before Shopify', async () => {
        flagDoc({ enabled: false, allowedUids: ['owner'] });
        await expect(call(index_1.getMerchPrices, { countryCode: 'GB' })).rejects
            .toMatchObject({ code: 'permission-denied' });
        await expect(call(index_1.createMerchCart, { variantId: '1' })).rejects
            .toMatchObject({ code: 'permission-denied' });
        expect(mockFetch).not.toHaveBeenCalled();
    });
    test('a missing or unreadable flag refuses everyone', async () => {
        flagDoc(undefined);
        await expect((0, commerceGate_1.assertCommerceAllowed)('u1')).rejects
            .toMatchObject({ code: 'permission-denied' });
        mockCollection.mockImplementation(() => { throw new Error('down'); });
        await expect((0, commerceGate_1.assertCommerceAllowed)('u1')).rejects
            .toMatchObject({ code: 'permission-denied' });
        mockCollection.mockReset();
    });
});
//# sourceMappingURL=commerceGate.test.js.map