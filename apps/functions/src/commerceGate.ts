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
 * Who may buy (M247, ADR-189; countries M271): the Firestore flag
 * `feature_flags/commerce`, the same document the app reads.
 *
 * ```json
 * { "enabled": true,                         // master switch for everyone
 *   "allowedCountries": ["AU", "GB", "NZ"],  // when enabled: only these
 *   "allowedUids": ["<uid>"] }               // always, any country, even off
 * ```
 *
 * A listed uid may always buy. Otherwise `enabled` must be true and, when
 * [country] is given and `allowedCountries` is a non-empty list, the country
 * must be in it. A missing or unreadable flag allows no one.
 */
export function isCommerceAllowed(
  flag: { [key: string]: unknown } | undefined,
  uid: string | undefined,
  country?: string,
): boolean {
  if (!flag) return false;
  const uids = flag['allowedUids'];
  if (uid !== undefined && Array.isArray(uids) && uids.includes(uid)) return true;
  if (flag['enabled'] !== true) return false;
  if (country === undefined) return true;
  const countries = flag['allowedCountries'];
  if (!Array.isArray(countries) || countries.length === 0) return true;
  return countries.map((c) => String(c).toUpperCase()).includes(country.toUpperCase());
}

/**
 * Throws unless commerce is enabled on this deployment AND the flag lets
 * [uid] buy (shipping to [country], when given): `failed-precondition` when
 * off, `permission-denied` when the account or country isn't let in.
 */
export async function assertCommerceAllowed(uid: string | undefined, country?: string): Promise<void> {
  assertCommerceEnabled();
  let flag: { [key: string]: unknown } | undefined;
  try {
    const snap = await getFirestore().collection('feature_flags').doc('commerce').get();
    flag = snap.exists ? snap.data() : undefined;
  } catch (e) {
    console.error('[commerce] feature flag unreadable', e);
    flag = undefined;
  }
  if (!isCommerceAllowed(flag, uid, country)) {
    throw new HttpsError(
      'permission-denied',
      country !== undefined && isCommerceAllowed(flag, uid)
        ? `Purchasing isn't available in ${country} yet.`
        : 'Purchasing is not available.',
    );
  }
}
