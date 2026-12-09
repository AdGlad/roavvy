// M256 — the tanks' cart mockup: front and back on one image, like the tee's.

import { frontAndBack } from '../mockupCollage';
import { ghostStyles } from '../garments';

test('the tanks ask for the ghost front and back; the tee keeps its collage', () => {
  expect(ghostStyles('tank')).toEqual({ front: 26124, back: 26125 });
  expect(ghostStyles('rib')).toEqual({ front: 22781, back: 22782 });
  expect(ghostStyles('tee')).toBeNull();
});

test('front and back are told apart by style, then by view', () => {
  const styles = { front: 26124, back: 26125 };
  expect(
    frontAndBack(
      [
        { style_id: 26125, view: 'Back', mockup_url: 'b' },
        { style_id: 26124, view: 'Front', mockup_url: 'f' },
      ],
      styles,
    ),
  ).toEqual({ front: 'f', back: 'b' });
  expect(frontAndBack([{ view: 'front', mockup_url: 'f' }], styles)).toEqual({
    front: 'f',
    back: null,
  });
});

// The joined image itself (square 1000², transparent, back top-left, front
// bottom-right over it) is checked against real Printful mockups by hand —
// sharp is mocked in these tests (it ships Linux binaries only).
