# M291 (optional): How you compare with other Roavvy travellers

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/functions`
(scheduled), `firestore.rules`, web Overview and Global.

## Goal
Add context to "17 countries", for example "more than 82% of Roavvy
travellers", without exposing anyone's data.

## Design
- **A nightly scheduled function `computeGlobalStats`:**
  - It reads the effective country counts per user from a collection-group
    query over `inferred_visits`, `user_added` and `user_removed`.
  - It writes **only aggregates** to `public_stats/global`:
    - `userCount`;
    - the distribution of countries per user (histogram buckets);
    - the percentiles;
    - the top 20 countries by share of users who've been;
    - the share of users per continent.
- **Privacy threshold:** don't publish anything when `userCount < 50`, or
  any per-country share backed by fewer than 10 users. The web hides the
  comparison until then.
- **Rules:** any signed-in user can read `public_stats/global`; writes come
  from the server only.
- **Cost:** about 100s of docs per run today. Note the read cost at 10k
  users, and switch to incremental counters later if needed.
- **Web display:**
  - Overview: "More countries than N% of Roavvy travellers".
  - Global: "Most-visited by Roavvy travellers", with the user's ✓ beside
    each.

## Acceptance
- On dev with seeded data, the function writes aggregates and the web shows
  the comparison.
- Below the threshold, nothing is shown.
- The privacy review in M292 signs it off.
