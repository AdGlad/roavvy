# M326: Next node and empty state

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## UX
- The first item on the path is the **next node**:
  - an r40 white disc with a progress arc in the primary colour;
  - a slow 2 s pulse, which stops with Reduce Motion;
  - a bold goal label, for example "2 more countries → Europe Explorer" or
    "120 XP to Pathfinder".
- Tapping it opens a **goal sheet**:
  - the chosen goal, with a progress bar and how to get there ("Scan new
    photos", "Add dates to a trip", "Visit a UNESCO site in France");
  - then the next 2–3 goals;
  - and a "See all badges" link to Stats.
- **Empty state:** the next node becomes "Scan your photos to start your
  journey", with a filled **Scan** button. It shows the photo-permission
  note, using the same wording as onboarding.

## Architecture
- **`NextGoalEngine`** (shared_models, pure):
  `rank(achievements, unlocked, progress, xpState) → List<Goal>`.
- Scoring: progress fraction × reachability weight. Goals that can be
  reached without travel weigh 1.0 and goals that need a new trip weigh
  0.6. Ties are broken by the smallest remaining amount.
- The level-up goal is always a candidate. Goals that are impossible
  today are excluded.
- Reuses the progress maths from the Stats "next achievements" carousel,
  which moves into shared_models so both screens agree.

## Acceptance
- Engine unit tests: no data; one away from a badge; level goal beats a
  far badge; a goal that needs travel loses to a reachable one.
- Tapping the node logs `journey_next_tap`.
- Widget tests for the empty state and the next node.
- Copy check: no urgency words ("SO CLOSE!", "hurry") on travel goals.
