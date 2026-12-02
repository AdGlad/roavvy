// M235 "Buy again": the Signature tee an order was (pack, countries, print
// layout, Roavvy mark, shirt, size), sent by the app as the optional
// `teeDesign` field of createMerchCart and stored on the MerchConfig so My
// orders can reopen it. The server never acts on it; it only keeps it.

/** The most countries one tee shows (a pair, or a group of up to 60: M241). */
export const TEE_DESIGN_MAX_COUNTRIES = 60;

/** The largest teeDesign kept, as JSON. A real one is a few hundred bytes. */
export const TEE_DESIGN_MAX_JSON = 4000;

/**
 * [value] as a storable plain object, or null when it is absent or not a
 * teeDesign: not a plain object, no `countries` list of 1..TEE_DESIGN_MAX_COUNTRIES strings,
 * or larger than [TEE_DESIGN_MAX_JSON]. Never throws — a bad teeDesign must
 * not stop a sale; the order is simply not re-buyable.
 */
export function sanitizeTeeDesign(value: unknown): Record<string, unknown> | null {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return null;
  const countries = (value as Record<string, unknown>).countries;
  if (
    !Array.isArray(countries) ||
    countries.length < 1 ||
    countries.length > TEE_DESIGN_MAX_COUNTRIES ||
    !countries.every((c) => typeof c === 'string' && c.length === 2)
  ) {
    return null;
  }
  let json: string;
  try {
    json = JSON.stringify(value);
  } catch {
    return null;
  }
  if (json.length > TEE_DESIGN_MAX_JSON) return null;
  // A JSON round trip keeps only plain data (no prototypes, functions or
  // undefined), which is all Firestore should be given.
  return JSON.parse(json) as Record<string, unknown>;
}
