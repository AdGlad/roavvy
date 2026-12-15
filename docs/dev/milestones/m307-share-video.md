# M307: Share video

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: `apps/mobile_flutter`,
`ios/Runner`.

## Scope
- **Encoder (iOS native):** a `roavvy/video_encoder` method channel backed
  by `AVAssetWriter`: H.264, 1080×1920 (or 1080×1350), 30 fps, about
  6 Mbit/s, `.mp4` in the temp folder. Calls: `start(w, h, fps, path)`,
  `addFrame(rgbaBytes)`, `finish()`, `cancel()`. No third-party library.
- **Frames:** the chosen style's `paint` at `t = frame / (frames − 1)`;
  8 seconds = 240 frames. The last second holds on the finished card, so
  apps that show the last frame as a thumbnail show the full card.
- Frames are rendered and sent one at a time so memory stays flat.
- **Sound (owner decision 2026-12-16):** the scan-replay sounds. Build
  the tones for each country lighting up with `replay_tone_generator.dart`
  into one PCM track and write it with an `AVAssetWriterInput` audio input
  (AAC).
- **UX:** "Making your video… N%" with Cancel. On failure: "Couldn't make
  the video. Share the image instead?"
- Android is out of scope (the app is iOS-first); the button is hidden
  there.

## Acceptance
- Encodes an 8 s Story video in under 15 s on an iPhone 12; file under
  10 MB.
- Plays in Messages, WhatsApp, Instagram Story and Reels, and TikTok.
- Cancelling deletes the partial file.
