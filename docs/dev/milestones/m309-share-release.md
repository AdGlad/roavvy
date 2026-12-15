# M309: Share release

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: all.

## Scope
- **Analytics** (Firebase Analytics, no personal data): `share_card_open`,
  `share_card_shared` with `style`, `format`, `kind` (image, video,
  instagram_story), and `share_card_video_failed`.
- **Dev test on device** (owner): every style × format; share to Messages,
  WhatsApp, Instagram post, Story and Reel, TikTok, Facebook.
- **Release:** version bump, TestFlight build, App Store submission only
  with owner approval. "What's New": "New share cards: show off your
  travels with a glowing globe, your flags or your passport stamps, as an
  image or a video."

## Acceptance
- All M303–M308 acceptance checks pass on device.
- Analytics events show in the dev DebugView.
