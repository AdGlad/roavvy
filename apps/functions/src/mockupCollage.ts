// The tanks' cart mockup: front and back side by side on one image (M256).
//
// The tee's mockup is Printful's "Collage (Front and Back)" style (24458), a
// single image of both sides. Neither tank offers a collage style, so their
// mockup task asks for the ghost front and ghost back views and the webhook
// joins them here, the same way round as the tee's: front on the left.

/** A Printful v2 mockup in a finished task. */
export type TaskMockup = {
  style_id?: number;
  view?: string;
  placement?: string;
  mockup_url?: string | null;
};

/**
 * The front and back mockup URLs of a finished task, by view (then by the
 * requested style order). Null for a side the task didn't return.
 */
export function frontAndBack(
  mockups: TaskMockup[],
  styles: { front: number; back: number },
): { front: string | null; back: string | null } {
  const withUrl = mockups.filter((m) => !!m.mockup_url);
  const find = (style: number, view: string): string | null =>
    (withUrl.find((m) => m.style_id === style) ??
      withUrl.find((m) => (m.view ?? '').toLowerCase() === view))?.mockup_url ?? null;
  return { front: find(styles.front, 'front'), back: find(styles.back, 'back') };
}

/**
 * M259: [sides] with any face the design doesn't print dropped, so the cart
 * never joins a blank side. When neither face is known to print (an older
 * config), [sides] is returned unchanged.
 */
export function printedSides(
  sides: { front: string | null; back: string | null },
  prints: { front: boolean; back: boolean },
): { front: string | null; back: string | null } {
  if (!prints.front && !prints.back) return sides;
  return {
    front: prints.front ? sides.front : null,
    back: prints.back ? sides.back : null,
  };
}

/**
 * Joins [front] and [back] (PNG bytes) the way Printful's tee collage is laid
 * out: a square, transparent [size]² image with the back view top-left and
 * the front view bottom-right, overlapping it, each at [scale] of the
 * square. Returns PNG bytes.
 */
export async function composeFrontBack(
  front: Buffer,
  back: Buffer,
  size = 1000,
  scale = 0.75,
): Promise<Buffer> {
  const sharp = (await import('sharp')).default;
  const side = Math.round(size * scale);
  const clear = { r: 0, g: 0, b: 0, alpha: 0 };
  const resize = (b: Buffer) =>
    sharp(b).resize(side, side, { fit: 'contain', background: clear }).png().toBuffer();
  const [f, b] = await Promise.all([resize(front), resize(back)]);
  return sharp({ create: { width: size, height: size, channels: 4, background: clear } })
    .composite([
      { input: b, left: 0, top: 0 },
      { input: f, left: size - side, top: size - side },
    ])
    .png()
    .toBuffer();
}
