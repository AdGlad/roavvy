"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.commerceEnabled = void 0;
exports.assertCommerceEnabled = assertCommerceEnabled;
exports.isCommerceAllowed = isCommerceAllowed;
exports.assertCommerceAllowed = assertCommerceAllowed;
const firestore_1 = require("firebase-admin/firestore");
const params_1 = require("firebase-functions/params");
const https_1 = require("firebase-functions/v2/https");
/**
 * Server-side commerce kill switch (ADR-180, M187).
 *
 * Off unless the deployed project sets COMMERCE_ENABLED=true (see
 * `.env.<projectId>`). While off, the commerce callables refuse before any
 * Shopify, Printful or Firestore work, whatever build or request calls them.
 * Webhooks stay deployed: without orders they have nothing to do.
 */
exports.commerceEnabled = (0, params_1.defineBoolean)('COMMERCE_ENABLED', {
    default: false,
    description: 'Allow merch pricing and cart creation (ADR-180).',
});
/** Throws `failed-precondition` unless commerce is enabled. */
function assertCommerceEnabled() {
    if (!exports.commerceEnabled.value()) {
        throw new https_1.HttpsError('failed-precondition', 'Purchasing is not available.');
    }
}
/**
 * Who may buy (M247, ADR-189): the Firestore flag `feature_flags/commerce`,
 * the same document the app reads. `enabled` opens purchasing to everyone;
 * otherwise only `allowedUids`. A missing or unreadable flag allows no one.
 */
function isCommerceAllowed(flag, uid) {
    if (!flag)
        return false;
    if (flag['enabled'] === true)
        return true;
    const uids = flag['allowedUids'];
    return uid !== undefined && Array.isArray(uids) && uids.includes(uid);
}
/**
 * Throws unless commerce is enabled on this deployment AND the flag lets
 * [uid] buy: `failed-precondition` when off, `permission-denied` when the
 * account isn't let in yet.
 */
async function assertCommerceAllowed(uid) {
    assertCommerceEnabled();
    let flag;
    try {
        const snap = await (0, firestore_1.getFirestore)().collection('feature_flags').doc('commerce').get();
        flag = snap.exists ? snap.data() : undefined;
    }
    catch (e) {
        console.error('[commerce] feature flag unreadable', e);
        flag = undefined;
    }
    if (!isCommerceAllowed(flag, uid)) {
        throw new https_1.HttpsError('permission-denied', 'Purchasing is not available.');
    }
}
//# sourceMappingURL=commerceGate.js.map