# M308: Instagram Stories button

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: `apps/mobile_flutter`,
`ios/Runner`.

## Scope
- Add `instagram-stories` to `LSApplicationQueriesSchemes` in
  `ios/Runner/Info.plist`.
- A small native call that puts the image (`com.instagram.sharedSticker.backgroundImage`)
  or video (`…backgroundVideo`) on the pasteboard with a 5-minute expiry,
  then opens `instagram-stories://share?source_application=<FacebookAppID>`.
  Uses the existing `FacebookAppID` from `Info.plist`.
- The button only shows when `canOpenURL(instagram-stories://)` is true.
- Shares the Story format; if the person picked Post, the Story version is
  rendered for this button.

## Acceptance
- On device with Instagram installed: the story editor opens with the card
  (image) and with the video (after M307).
- Without Instagram the button is hidden.
- The Facebook App ID is registered for Instagram sharing in the Meta
  developer console (owner step if needed).
