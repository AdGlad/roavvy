// The edit, in seconds. Scenes overlap by FADE so they crossfade.
// App clips come from scripts/cut_app.py (real app, recorded on a simulator);
// b-roll from scripts/gen_broll.py (Veo); audio from gen_voiceover.py / gen_music.py.

export const FPS = 30;
export const FADE = 0.4;

export type Scene =
  | {kind: 'broll'; src: string; start: number; dur: number; trim?: number; caption?: string; sub?: string}
  | {kind: 'app'; src: string; start: number; dur: number; trim?: number; caption: string; sub?: string}
  | {kind: 'end'; start: number; dur: number};

export const SCENES: Scene[] = [
  {kind: 'broll', src: 'broll/01_terrace_2.mp4', start: 0, dur: 3.4, trim: 1, caption: "You've been everywhere."},
  {kind: 'broll', src: 'broll/02_market_1.mp4', start: 3.4, dur: 3.2, trim: 1.5, caption: 'Your photos remember it all.'},
  {kind: 'app', src: 'app/app_intro.mp4', start: 6.6, dur: 4.2, caption: 'Meet Roavvy', sub: 'Your travels, discovered'},
  {kind: 'app', src: 'app/app_scan.mp4', start: 10.8, dur: 6.0, caption: 'Scans privately', sub: 'Your photos never leave your phone'},
  {kind: 'app', src: 'app/app_map.mp4', start: 16.8, dur: 4.4, caption: 'Your world lights up'},
  {kind: 'app', src: 'app/app_summary.mp4', start: 21.2, dur: 3.0, caption: 'Your travel map, ready', sub: '16 countries from 60 photos'},
  {kind: 'app', src: 'app/app_journey.mp4', start: 24.2, dur: 3.0, caption: 'Relive every trip', sub: '21 trips · 5 continents'},
  {kind: 'app', src: 'app/app_stats.mp4', start: 27.2, dur: 3.0, caption: 'Level up as you go', sub: 'Achievements · Daily challenges'},
  {kind: 'app', src: 'app/app_tee.mp4', start: 30.2, dur: 5.2, caption: 'Wear where you’ve been', sub: 'One-of-a-kind travel tees'},
  {kind: 'broll', src: 'broll/04_summit_1.mp4', start: 35.4, dur: 3.4, trim: 2, caption: 'Where to next?'},
  {kind: 'end', start: 38.8, dur: 5.2},
];

// Voiceover lines and where they start.
export const VO: {src: string; at: number}[] = [
  {src: 'audio/vo1.wav', at: 0.4},
  {src: 'audio/vo2.wav', at: 6.9},
  {src: 'audio/vo3.wav', at: 11.0},
  {src: 'audio/vo4.wav', at: 17.2},
  {src: 'audio/vo5.wav', at: 24.5},
  {src: 'audio/vo6.wav', at: 30.6},
  {src: 'audio/vo7.wav', at: 39.2},
];

export const MUSIC = 'audio/music_bed.wav';

export const TOTAL = Math.max(...SCENES.map((s) => s.start + s.dur));

export const COLOURS = {
  navy: '#001F3F',
  deep: '#0D1B2A',
  night: '#1A1A2E',
  blue: '#2F80ED',
  gold: '#F2C94C',
  coral: '#FF6B6B',
  mint: '#2ED8B6',
  warm: '#F8F6F0',
};
