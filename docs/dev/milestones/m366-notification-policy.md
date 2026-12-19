# M366: Notification policy and settings

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 4. Area: `apps/mobile_flutter`. Flag `ux_v3_structure`.

## Architecture
- `NotificationPolicy` wraps `NotificationService`: every scheduler asks the
  policy, which applies per-type preferences, quiet hours (default
  21:00–08:00), **max 1 per day** by priority (order update > memory >
  challenge > recap > scan nudge), no delivery while the app is in the
  foreground, and deep links to the exact target (badge, challenge,
  country, recap, order).

## UX
- You → Notifications: switches per type with an example line each, quiet
  hours, "Send a test".
- Copy: personal, never guilt. Scan nudge uses the last trip ("Back from
  anywhere since Japan in October?").
- Challenge reminders off until opted in after the first play (M359).

## Acceptance
- Policy unit tests (cap, quiet hours, priority, foreground); each type
  deep-links correctly; existing memory notifications unchanged in spirit.
