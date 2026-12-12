import React from 'react';
import {Composition, registerRoot} from 'remotion';
import {Promo} from './Promo';
import {FPS, TOTAL} from './timeline';

const Root: React.FC = () =>
  React.createElement(Composition, {
    id: 'Promo',
    component: Promo,
    durationInFrames: Math.round(TOTAL * FPS),
    fps: FPS,
    width: 1080,
    height: 1920,
  });

registerRoot(Root);
