// What a Printful order contains (M234).
//
// The order is built from the MerchConfig — the tee's variant, quantity and
// print files — and NEVER from the Shopify order's line items, so add-on lines
// such as the mark-free upgrade (a $5 checkout line with no physical product)
// can never become a Printful item.

export type PrintfulFile = { type: string; url: string };
export type PrintfulItem = { variant_id: number; quantity: number; files: PrintfulFile[] };

/**
 * The tee's files, in Printful v1 file types. The Roavvy mark's outside
 * back-neck label (`label_outside`) is sent only when there is no back file:
 * Printful refuses it alongside a back print, and on a printed back the mark
 * is already drawn into the back file.
 */
export function printfulOrderFiles(
  frontUrl: string | null,
  backUrl: string | null,
  labelOutsideUrl: string | null,
): PrintfulFile[] {
  const files: PrintfulFile[] = [];
  if (frontUrl) files.push({ type: 'front', url: frontUrl });
  if (backUrl) files.push({ type: 'back', url: backUrl });
  if (labelOutsideUrl && !backUrl) files.push({ type: 'label_outside', url: labelOutsideUrl });
  return files;
}

/** Exactly one item: the tee. Add-on lines are never Printful items. */
export function printfulOrderItems(
  printfulVariantId: number,
  quantity: number,
  files: PrintfulFile[],
): PrintfulItem[] {
  return [{ variant_id: printfulVariantId, quantity, files }];
}
