# M351: Next year and the archive

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase C. Area: `apps/mobile_flutter`.

## UX
- **Next slide** (sunrise ground): "Make 2027 yours." Offers the travel
  season goal (M340) with a one-tap target (1, 3 or 5 new places), the top
  next goal from `NextGoalEngine`, and the Quokka guide's line. Finishing
  here opens Journey with the goal at the top.
- **Archive**: a year picker (chips) in the recap header and an "Earlier
  years" row on Stats opens any past year's recap, any time of year.
- **Timing**:
  - 1 December: "Your 2026 in Travel… so far" (banner, Journey node,
    notification at 09:00 local).
  - 1 January: "Updated with your December trips" (notification only if
    December added a trip or country).
  - Promotions hide after 31 January; the archive stays.

## Acceptance
- Season goal set from the recap appears on Journey (M340 store).
- Archive opens every year with at least one trip, and the current year.
- Notifications fire at local time and respect the user's notification
  settings.
