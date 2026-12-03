import { getFirestore } from 'firebase-admin/firestore';
import { defineBoolean } from 'firebase-functions/params';
import { HttpsError } from 'firebase-functions/v2/https';

/**
 * Server-side commerce kill switch (ADR-180, M187).
 *
 * Off unless the deployed project sets COMMERCE_ENABLED=true (see
 * `.env.<projectId>`). While off, the commerce callables refuse before any
 * Shopify, Printful or Firestore work, whatever build or request calls them.
 * Webhooks stay deployed: without orders they have nothing to do.
 */
export const commerceEnabled = defineBoolean('COMMERCE_ENABLED', {
  default: false,
  description: 'Allow merch pricing and cart creation (ADR-180).',
});

/** Throws `failed-precondition` unless commerce is enabled. */
export function assertCommerceEnabled(): void {
  if (!commerceEnabled.value()) {
    throw new HttpsError('failed-precondition', 'Purchasing is not available.');
  }
}

/**
 * Who may buy (M247, ADR-189): the Firestore flag `feature_flags/commerce`,
 * the same document the app reads. `enabled` opens purchasing to everyone;
 * otherwise only `allowedUids`. A missing or unreadable flag allows no one.
 */
export function isCommerceAllowed(
  flag: { [key: string]: unknown } | undefined,
  uid: string | undefined,
): boolean {
  if (!flag) return false;
  if (flag['enabled'] === true) return true;
  const uids = flag['allowedUids'];
  return uid !== undefined && Array.isArray(uids) && uids.includes(uid);
}

/**
 * Throws unless commerce is enabled on this deployment AND the flag lets
 * [uid] buy: `failed-precondition` when off, `permission-denied` when the
 * account isn't let in yet.
 */
export async function assertCommerceAllowed(uid: string | undefined): Promise<void> {
  assertCommerceEnabled();
  let flag: { [key: string]: unknown } | undefined;
  try {
    const snap = await getFirestore().collection('feature_flags').doc('commerce').get();
    flag = snap.exists ? snap.data() : undefined;
  } catch (e) {
    console.error('[commerce] feature flag unreadable', e);
    flag = undefined;
  }
  if (!isCommerceAllowed(flag, uid)) {
    throw new HttpsError('permission-denied', 'Purchasing is not available.');
  }
}
