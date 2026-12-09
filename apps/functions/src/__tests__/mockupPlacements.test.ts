import { buildMockupPlacements, FULL_PRINT_AREA, frontLayerPosition } from '../mockupPlacements';

describe('buildMockupPlacements', () => {
  const front = 'https://x/front.png';
  const back = 'https://x/back.png';

  it('lays a full-area front print file (Signature tees) over the whole print area', () => {
    const p = buildMockupPlacements(front, null, 'front_left', true);
    expect(p).toEqual([
      { placement: 'front', technique: 'dtg', layers: [{ type: 'file', url: front, position: FULL_PRINT_AREA }] },
    ]);
    expect(FULL_PRINT_AREA).toEqual({ top: 0, left: 0, width: 12, height: 16 });
  });

  it('positions the legacy cropped mockup copy by its chest placement', () => {
    const p = buildMockupPlacements(front, null, 'left_chest', false);
    expect(p[0].layers[0].position).toEqual(frontLayerPosition('left_chest'));
    expect(p[0].layers[0].position).toEqual({ top: 3.0, left: 8.25, width: 3.5, height: 3.5 });
  });

  it('includes front and back together (front + back / crest combinations)', () => {
    const p = buildMockupPlacements(front, back, 'front', true);
    expect(p.map((x) => x.placement)).toEqual(['front', 'back']);
    // M259: the back is laid over the whole back area explicitly.
    expect(p[1].layers).toEqual([{ type: 'file', url: back, position: FULL_PRINT_AREA }]);
  });

  it('back only', () => {
    expect(buildMockupPlacements(null, back, 'center', false).map((x) => x.placement)).toEqual(['back']);
  });

  it('nothing to print, no placements', () => {
    expect(buildMockupPlacements(null, null, 'center', false)).toEqual([]);
  });
});
