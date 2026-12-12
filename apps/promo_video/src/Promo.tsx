import React from 'react';
import {
  AbsoluteFill,
  Audio,
  Img,
  interpolate,
  OffthreadVideo,
  Sequence,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import {COLOURS, FADE, FPS, MUSIC, SCENES, Scene, TOTAL, VO} from './timeline';

const font =
  '-apple-system, "SF Pro Display", "Helvetica Neue", Helvetica, Arial, sans-serif';

const f = (s: number) => Math.round(s * FPS);

/** Fades a scene in and out at its edges. */
const useEdgeFade = (dur: number, first: boolean) => {
  const frame = useCurrentFrame();
  const fin = first ? 1 : interpolate(frame, [0, f(FADE)], [0, 1], {extrapolateRight: 'clamp'});
  const fout = interpolate(frame, [f(dur), f(dur + FADE)], [1, 0], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
  });
  return Math.min(fin, fout);
};

const Caption: React.FC<{text: string; sub?: string; top?: boolean}> = ({text, sub, top}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const pop = spring({frame: frame - 4, fps, config: {damping: 14, stiffness: 120}});
  const subPop = spring({frame: frame - 12, fps, config: {damping: 16}});
  return (
    <div
      style={{
        position: 'absolute',
        left: 60,
        right: 60,
        ...(top ? {top: 150} : {bottom: 260}),
        textAlign: 'center',
        fontFamily: font,
        color: 'white',
      }}
    >
      <div
        style={{
          fontSize: 84,
          fontWeight: 800,
          letterSpacing: -1.5,
          lineHeight: 1.05,
          textShadow: '0 6px 30px rgba(0,0,0,0.55)',
          transform: `translateY(${(1 - pop) * 40}px) scale(${0.92 + 0.08 * pop})`,
          opacity: pop,
        }}
      >
        {text}
      </div>
      {sub ? (
        <div
          style={{
            marginTop: 22,
            fontSize: 44,
            fontWeight: 600,
            color: COLOURS.gold,
            textShadow: '0 4px 20px rgba(0,0,0,0.5)',
            opacity: subPop,
            transform: `translateY(${(1 - subPop) * 20}px)`,
          }}
        >
          {sub}
        </div>
      ) : null}
    </div>
  );
};

const Broll: React.FC<{s: Extract<Scene, {kind: 'broll'}>; first: boolean}> = ({s, first}) => {
  const frame = useCurrentFrame();
  const opacity = useEdgeFade(s.dur, first);
  const scale = interpolate(frame, [0, f(s.dur + FADE)], [1.0, 1.08]);
  return (
    <AbsoluteFill style={{opacity, backgroundColor: 'black'}}>
      <AbsoluteFill style={{transform: `scale(${scale})`}}>
        <OffthreadVideo
          src={staticFile(s.src)}
          startFrom={f(s.trim ?? 0)}
          muted
          style={{width: '100%', height: '100%', objectFit: 'cover'}}
        />
      </AbsoluteFill>
      <AbsoluteFill
        style={{background: 'linear-gradient(180deg, rgba(0,0,0,0) 55%, rgba(0,0,0,0.65) 100%)'}}
      />
      {s.caption ? <Caption text={s.caption} sub={s.sub} /> : null}
    </AbsoluteFill>
  );
};

const Backdrop: React.FC = () => {
  const frame = useCurrentFrame();
  const a = interpolate(frame, [0, 300], [0, 40]);
  return (
    <AbsoluteFill
      style={{
        background: `radial-gradient(circle at ${30 + a}% 18%, ${COLOURS.blue}55 0%, transparent 45%),
                     radial-gradient(circle at ${80 - a / 2}% 88%, ${COLOURS.mint}40 0%, transparent 40%),
                     linear-gradient(170deg, ${COLOURS.navy} 0%, ${COLOURS.night} 100%)`,
      }}
    />
  );
};

// Simulator recordings are 1179×2556 (iPhone 15 Pro, iOS 17.5).
const PHONE_H = 1330;
const PHONE_W = Math.round((PHONE_H * 1179) / 2556);

const Phone: React.FC<{src: string; trim?: number}> = ({src, trim}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const rise = spring({frame, fps, config: {damping: 18, stiffness: 90}});
  const bezel = 16;
  return (
    <div
      style={{
        position: 'absolute',
        left: (1080 - PHONE_W - bezel * 2) / 2,
        top: 470 + (1 - rise) * 120,
        width: PHONE_W + bezel * 2,
        height: PHONE_H + bezel * 2,
        borderRadius: 92,
        background: '#0b0b0f',
        padding: bezel,
        boxShadow: '0 40px 120px rgba(0,0,0,0.6), 0 0 0 3px #2a2a33 inset',
      }}
    >
      <div style={{width: PHONE_W, height: PHONE_H, borderRadius: 78, overflow: 'hidden', background: 'black'}}>
        <OffthreadVideo
          src={staticFile(src)}
          startFrom={f(trim ?? 0)}
          muted
          style={{width: '100%', height: '100%', objectFit: 'cover'}}
        />
      </div>
    </div>
  );
};

const App: React.FC<{s: Extract<Scene, {kind: 'app'}>}> = ({s}) => {
  const opacity = useEdgeFade(s.dur, false);
  return (
    <AbsoluteFill style={{opacity}}>
      <Backdrop />
      <Caption text={s.caption} sub={s.sub} top />
      <Phone src={s.src} trim={s.trim} />
    </AbsoluteFill>
  );
};

const End: React.FC = () => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const opacity = interpolate(frame, [0, f(FADE)], [0, 1], {extrapolateRight: 'clamp'});
  const icon = spring({frame: frame - 3, fps, config: {damping: 12}});
  const text = spring({frame: frame - 12, fps, config: {damping: 16}});
  const cta = spring({frame: frame - 24, fps, config: {damping: 16}});
  const mascot = spring({frame: frame - 30, fps, config: {damping: 10}});
  return (
    <AbsoluteFill style={{opacity, fontFamily: font, color: 'white', alignItems: 'center'}}>
      <Backdrop />
      <Img
        src={staticFile('app/icon.png')}
        style={{
          position: 'absolute',
          top: 470,
          width: 300,
          height: 300,
          borderRadius: 68,
          boxShadow: '0 30px 80px rgba(0,0,0,0.5)',
          transform: `scale(${icon})`,
        }}
      />
      <div
        style={{
          position: 'absolute',
          top: 830,
          width: '100%',
          textAlign: 'center',
          opacity: text,
          transform: `translateY(${(1 - text) * 30}px)`,
        }}
      >
        <div style={{fontSize: 130, fontWeight: 800, letterSpacing: -3}}>Roavvy</div>
        <div style={{fontSize: 54, fontWeight: 600, color: COLOURS.gold, marginTop: 6}}>
          Your travels, discovered.
        </div>
      </div>
      <div
        style={{
          position: 'absolute',
          top: 1150,
          padding: '26px 56px',
          borderRadius: 999,
          background: 'white',
          color: COLOURS.navy,
          fontSize: 46,
          fontWeight: 800,
          opacity: cta,
          transform: `scale(${0.85 + 0.15 * cta})`,
        }}
      >
        Free on the App Store
      </div>
      <Img
        src={staticFile('app/quokka_wave_cut.png')}
        style={{
          position: 'absolute',
          bottom: 40,
          right: 40,
          width: 380,
          transform: `translateY(${(1 - mascot) * 400}px) rotate(${(1 - mascot) * 12}deg)`,
        }}
      />
    </AbsoluteFill>
  );
};

export const Promo: React.FC = () => {
  const frame = useCurrentFrame();
  const total = f(TOTAL);
  const musicVol = interpolate(
    frame,
    [0, f(0.8), total - f(2.5), total],
    [0, 0.32, 0.32, 0],
    {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'},
  );
  return (
    <AbsoluteFill style={{backgroundColor: 'black'}}>
      {SCENES.map((s, i) => (
        <Sequence key={i} from={f(s.start)} durationInFrames={f(s.dur + FADE)}>
          {s.kind === 'broll' ? (
            <Broll s={s} first={i === 0} />
          ) : s.kind === 'app' ? (
            <App s={s} />
          ) : (
            <End />
          )}
        </Sequence>
      ))}
      <Audio src={staticFile(MUSIC)} volume={() => musicVol} />
      {VO.map((v) => (
        <Sequence key={v.src} from={f(v.at)}>
          <Audio src={staticFile(v.src)} volume={1} />
        </Sequence>
      ))}
    </AbsoluteFill>
  );
};
