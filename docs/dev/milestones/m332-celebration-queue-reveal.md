# M332: Celebration queue and post-scan reveal

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## Architecture
- **`CelebrationQueue`** (app-wide Riverpod service).
  - Input events: `newTrips`, `newCountries`, `achievementUnlocked`,
    `levelUp`, `recordSet`.
  - It classifies each event:
    - **Beat:** a routine new trip, a repeat country, or a minor badge.
    - **Moment:** a new continent; a country count of 5, 10, 25, 50, 100
      or 150; a level-up; a record.
  - Tier rules are read from Remote Config, so M343 can tune them.
  - Events from one scan merge into one sequence, at most 3 moments in
    order of importance. The rest roll up into a summary card.
  - **One tap skips everything** after 400 ms.
  - The commerce offer (ADR-094 level-up tee) is always last and behind
    the ADR-180 gates.
  - It plays from local data straight away, before sync.
  - It replaces the scattered unlock, level-up and discovery sheets. The
    Map celebration carousel becomes a consumer of the queue.

## UX
- **Post-scan reveal.** "See it on your Journey" on the scan result opens
  Journey and auto-scrolls to the newest node. New nodes drop in one by
  one, each with a stamp beat. Then any moments play over the path.
- **Moment layout:**
  - a full-screen dim;
  - a big number or emblem in Archivo Black (for example "10 COUNTRIES" or
    "NEW CONTINENT · ASIA");
  - the existing confetti, `celebration.mp3` and a heavy haptic;
  - one line of praise;
  - two buttons: **Share** (uses the share-card engine M303) and
    **Continue**.

## Acceptance
- Queue unit tests: merging, ordering, the cap, skip, and commerce placed
  last.
- On a device: a scan with 3 new countries and a new continent shows
  3 beats and then 1 moment; skip works; Calm mode is honoured.
- Analytics logs `celebration_shown` and `celebration_skipped` by tier.
