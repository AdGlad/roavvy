# Journey experiments (M343)

Part of the Journey forward path ([M325–M344 plan](../dev/milestones/m325-m344-plan.md), ADR-197, issue #367).
This page defines the three Journey A/B tests, the trip-cycle user states and
how to read the results. Each experiment gets a short **Results** section
below once it has run.

> **Status:** code only. Nothing is set up in the Firebase console yet. The
> owner does the console steps in [Owner set-up](#owner-set-up-console-steps)
> by hand.

## How it works in the app

- **Assignment.** Firebase A/B Testing puts each user in an arm by setting a
  Remote Config parameter. `ExperimentService`
  (`apps/mobile_flutter/lib/core/experiments/experiment_service.dart`) reads
  the parameter. Unknown or missing values fall back to the default, and
  **every default is today's behaviour**. If no experiment is running,
  nothing changes.
- **Nothing earned changes.** The arms change what is celebrated, how goals
  are ranked and whether the guide shows. They never change what is
  unlocked, XP, levels or records (M343 acceptance).
- **Phase flags come first.** Each experiment only does something where its
  feature is on:

  | Experiment | Needs |
  |---|---|
  | `exp_celebration_tiers` | `journey_v2_phase2` (the celebration queue) |
  | `exp_next_goal_ranking` | `journey_v2_phase1` (the next node) |
  | `exp_quokka` | `journey_v2_phase2` (the guide) |

  Target the experiment at users who have those flags on, or every arm reads
  the same.
- **Consent.** Analytics are off until the user opts in (M325). With consent
  off, no event and no user property reaches Firebase. The app still keeps
  the trip-cycle timestamps locally, so the state is right if the user opts
  in later. Users without consent are invisible to every readout. Firebase
  A/B Testing only counts users who send analytics, so this applies to it too.

## Trip-cycle user states

People use a travel app in bursts around trips, so "daily active" says
little. The user property `trip_cycle_state` follows the trip cycle instead.
It is computed on the device (`lib/core/analytics/trip_cycle.dart`) from a
few timestamps in shared_preferences (never synced):

| Value | Meaning |
|---|---|
| `new` | First opened less than 7 days ago. |
| `current` | Opened within the last 30 days, with no recent long gap. |
| `reactivated_after_trip` | A scan found new trips or countries after a gap of more than 30 days. The gap is measured either from the last open (the user came back after more than 30 days away) or from the last scan that found something new. The state lasts 30 days from that scan. |
| `dormant_between_trips` | Came back after more than 30 days away, and no scan has found anything new yet. The state lasts until such a scan, or for 30 days. |

When more than one applies, the order of priority is new, then reactivated,
then dormant, then current. The property is set on every app open (cold
start or resume), after every scan, and as soon as consent is granted. A
user property only updates while the app runs. A user who never comes back
keeps their last value, and BigQuery shows them as having no recent events.
To count dormant users who have *not* come back, use "no `session_start` in
30 days" in BigQuery.

## Events and user properties

| Name | Kind | Parameters | Use |
|---|---|---|---|
| `scan_completed` | event | `found_new` = 1 / 0 (Firebase parameters cannot be bool) | re-scan rate; the anchor for return |
| `app_return_after_scan` | event | `days` (whole days since the scan) | **primary metric**. Logged once per scan, on the first open between 1 hour and 7 days after it. |
| `journey_share` | event | none | share rate (from M325) |
| `celebration_shown` / `celebration_skipped` | event | `tier` (`beat`, `moment`, `summary`) | skip-rate guard rail (from M332) |
| `notification_opt_out` | event | none | guard rail. Logged when notifications were on at the last open and are off now. |
| `trip_cycle_state` | user property | see above | segmenting |
| `notif_enabled` | user property | `on` / `off` | guard rail |
| `exp_celebration_tiers`, `exp_next_goal_ranking`, `exp_quokka` | user property | the user's arm | splitting BigQuery readouts by arm (A/B Testing tracks its own arms) |

The 7-day return can also be computed in BigQuery from `scan_completed` and
`session_start`, without `app_return_after_scan`. The query below does
that. It is the better number, because it does not depend on the app
running the open hook.

## The experiments

All three share the same metrics:

- **Primary:** 7-day return after a scan.
- **Secondary:** share rate (`journey_share` per active user) and re-scan
  rate (users with 2 or more `scan_completed` within 28 days).
- **Guard rails:** skip rate (`celebration_skipped` / `celebration_shown`;
  stop if it is over 60 %, as in the plan's phase gates) and notification
  opt-out (`notification_opt_out` per user). Also crash-free sessions in
  Crashlytics.

### 1. Celebration tiers: `exp_celebration_tiers`

- **Hypothesis:** short beats for routine finds, plus full-screen moments for
  real milestones, make a scan feel rewarding without being tiring. That
  brings people back more than celebrating country-count milestones alone.
- **Arms:**
  - `beats_and_moments` (control, default): the M332 tier rules. Beats for
    trips, countries and badges. Moments for country milestones, new
    continents, level-ups and records, at most 3, with the rest in a summary.
  - `milestone_only`: only the country-count milestone plays (5, 10, 25…),
    as one full-screen moment. No beats and no other moments. Commerce keeps
    its own gates.
- **Watch for:** a higher skip rate in control (too much), or a lower return
  rate in `milestone_only` (too little).

### 2. Next-goal ranking: `exp_next_goal_ranking`

- **Hypothesis:** a next goal that can be reached without a new trip (a
  heritage site in a country already visited, a level) gives people
  something to do between trips. That raises return and next-node taps.
- **Arms:**
  - `reachable_first` (control, default): `NextGoalEngine` weighs goals
    that need a trip at 0.6 and the others at 1.0.
  - `closest_first`: every goal weighs 1.0, so the goal with the most
    progress leads, even if it needs a trip.
- **Extra secondary:** `journey_next_tap` per Journey open.

### 3. Quokka guide: `exp_quokka`

- **Hypothesis:** the guide makes the next goal more noticeable and the path
  feel friendlier. That raises next-node taps and return.
- **Arms:**
  - `on` (control, default): the guide shows unless the user hid it.
  - `off`: no guide, and its Settings switch is hidden. The user's own
    hidden/shown choice is kept, so it comes back when the experiment ends.
- **Extra secondary:** `journey_next_tap` per Journey open.

## Sample size and duration

This is a rough guide for a two-arm test on a proportion, with α = 0.05
(two-sided) and 80 % power:
n per arm ≈ 15.7 × p(1−p) / Δ².

| Baseline 7-day return (p) | Detectable change (Δ, absolute) | Users per arm |
|---|---|---|
| 30 % | 5 points | ~1,400 |
| 30 % | 3 points | ~3,700 |
| 50 % | 5 points | ~1,600 |

"Users" means consenting users who **completed a scan** during the
experiment. Only they can return after a scan. The app is live in GBR, AUS
and NZL only, so first measure the weekly count of consenting scanners
(query 3). Then:

- duration = users per arm × arms ÷ weekly consenting scanners, rounded
  **up to whole weeks**;
- run for **at least 14 days**, plus 7 days after the last enrolment for
  the return window to close;
- if that comes out at more than about 8 weeks, only a large effect can be
  detected. In that case, test for a 5-point change or run one experiment
  at a time with the full audience.

The three experiments use separate parameters, so they can run at the same
time. Each user is then in one arm of each. That is fine for main effects,
but the Quokka and next-goal tests both act on the next node. If both show
an effect, check the interaction in BigQuery (query 2 split by both
properties) before deciding.

## Reading results

### In Firebase A/B Testing

1. Set the experiment's **primary goal** to the custom event
   `app_return_after_scan`. Add `journey_share`, `scan_completed` and
   `celebration_skipped` as additional metrics. Crash-free users and
   retention come built in.
2. Wait until the console shows a **leader** with the "probability to beat
   baseline" over 95 % *and* the planned duration has passed. Don't stop
   early on the first good-looking day.
3. Check the guard rails before rolling out: skip rate (BigQuery query 4)
   and `notification_opt_out`.

Firebase's event goal counts users who logged the event at least once. That
is "returned after any scan", which is close enough. For the exact per-scan
rate, use BigQuery.

### In BigQuery (needs the Analytics → BigQuery export)

Replace `PROJECT.analytics_XXXX` with the export dataset.

**1. 7-day return after a scan, per scan (primary):**

```sql
WITH scans AS (
  SELECT user_pseudo_id, event_timestamp AS scan_ts,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'found_new') AS found_new,
    (SELECT value.string_value FROM UNNEST(user_properties) WHERE key = 'exp_celebration_tiers') AS arm
  FROM `PROJECT.analytics_XXXX.events_*`
  WHERE event_name = 'scan_completed'
    AND _TABLE_SUFFIX BETWEEN '20270101' AND '20270131'
),
opens AS (
  SELECT user_pseudo_id, event_timestamp AS open_ts
  FROM `PROJECT.analytics_XXXX.events_*`
  WHERE event_name = 'session_start'
    AND _TABLE_SUFFIX BETWEEN '20270101' AND '20270207'
)
SELECT arm, found_new,
  COUNT(*) AS scans,
  COUNTIF(EXISTS(
    SELECT 1 FROM opens o
    WHERE o.user_pseudo_id = s.user_pseudo_id
      AND o.open_ts BETWEEN s.scan_ts + 3600 * 1000000
                        AND s.scan_ts + 7 * 86400 * 1000000
  )) / COUNT(*) AS return_7d
FROM scans s
GROUP BY arm, found_new
ORDER BY arm, found_new;
```

Swap `exp_celebration_tiers` for `exp_next_goal_ranking` or `exp_quokka` to
read the other tests. A cross-check is the share of scans followed by
`app_return_after_scan`.

**2. Share and re-scan rate per arm:**

```sql
SELECT
  (SELECT value.string_value FROM UNNEST(user_properties) WHERE key = 'exp_quokka') AS arm,
  COUNT(DISTINCT user_pseudo_id) AS users,
  COUNTIF(event_name = 'journey_share') / COUNT(DISTINCT user_pseudo_id) AS shares_per_user,
  COUNTIF(event_name = 'scan_completed') / COUNT(DISTINCT user_pseudo_id) AS scans_per_user
FROM `PROJECT.analytics_XXXX.events_*`
WHERE _TABLE_SUFFIX BETWEEN '20270101' AND '20270128'
GROUP BY arm;
```

**3. Weekly consenting scanners (for the duration estimate):**

```sql
SELECT FORMAT_DATE('%G-W%V', PARSE_DATE('%Y%m%d', event_date)) AS week,
  COUNT(DISTINCT user_pseudo_id) AS scanners
FROM `PROJECT.analytics_XXXX.events_*`
WHERE event_name = 'scan_completed'
GROUP BY week ORDER BY week;
```

**4. Skip rate (guard rail) and trip-cycle mix:**

```sql
SELECT
  (SELECT value.string_value FROM UNNEST(user_properties) WHERE key = 'exp_celebration_tiers') AS arm,
  (SELECT value.string_value FROM UNNEST(user_properties) WHERE key = 'trip_cycle_state') AS state,
  COUNTIF(event_name = 'celebration_skipped') / NULLIF(COUNTIF(event_name = 'celebration_shown'), 0) AS skip_rate,
  COUNTIF(event_name = 'notification_opt_out') AS opt_outs
FROM `PROJECT.analytics_XXXX.events_*`
WHERE _TABLE_SUFFIX BETWEEN '20270101' AND '20270131'
GROUP BY arm, state;
```

The readout is reproducible: rerun these queries with the same date range.

### Deciding

- **Ship** the challenger only if its primary metric is better beyond the
  noise *and* no guard rail is worse: skip rate is not over 60 % and not
  clearly higher, opt-outs are not clearly higher, and crash-free sessions
  are unchanged.
- **Keep control** if the result is flat. The defaults stay as they are.
- Record the outcome in this page's Results section. Change a default only
  in a later change set, with an ADR note.

## Owner set-up (console steps)

These are **not done**. The owner does them. Do dev first with fake traffic
(M343 acceptance), and prod only after a release carries this code.

1. **App build:** ship a build that contains M343. Remote Config defaults
   are registered in code, so before that no parameter needs to exist.
2. **Remote Config parameters** (dev project first): create three string
   parameters with these defaults:
   - `exp_celebration_tiers` = `beats_and_moments`
   - `exp_next_goal_ranking` = `reachable_first`
   - `exp_quokka` = `on`
3. **Custom definitions** (Analytics → Custom definitions → user-scoped):
   `trip_cycle_state`, `notif_enabled`, `exp_celebration_tiers`,
   `exp_next_goal_ranking`, `exp_quokka`. Mark `app_return_after_scan`,
   `scan_completed` and `journey_share` as key events if they should show in
   reports. Register `found_new` and `days` as event-scoped custom
   dimensions/metrics.
4. **BigQuery export:** Project settings → Integrations → BigQuery → link,
   with the daily export (needed for the queries above). This may cost
   money on prod, so it needs the owner's decision.
5. **A/B Testing → Create experiment → Remote Config,** one per test:
   - Targeting: the iOS (and Android, once live) app. Add the condition
     that the needed `journey_v2_phase*` flag is true (see the table at the
     top), and a version ≥ the M343 build.
   - Exposure: start with 100 % of eligible users on dev; choose on prod.
   - Variants: control = the default value, variant = the other value.
   - Goal: `app_return_after_scan`. Other metrics: `journey_share`,
     `scan_completed`, `celebration_skipped`, `notification_opt_out`.
6. **Dev dry run with fake traffic:** on a dev build with consent on, use
   the A/B Testing "Manage test devices" option (with the device's
   installation ID) to force each arm. Check that `[analytics] user property
   exp_…` lines show in the debug console and that events show in
   DebugView. Run query 1 against the dev export to confirm the readout
   works.
7. **Prod:** start only after the owner approves the release and the
   privacy label (analytics, as in the M325 note). Then follow the duration
   rule above.

## Year in Travel recap (M352, ADR-198)

The recap (M345–M354) has its own funnel and two experiments on the same
M343 service. Events go through the same consent-gated `AppAnalytics`
(nothing before opt-in). Parameters are enums and buckets only: no places,
photos, country codes or exact counts. Code:
`lib/features/journey/recap/recap_analytics.dart`.

### Recap events

| Event | Parameters | Logged from |
|---|---|---|
| `recap_open` | `source` (`map_banner`, `stats_card`, `journey_node`, `notification`, `archive`); `year_offset` (current year minus recap year, 0–10, capped); `so_far` (`true` / `false`: the year is still in progress) | `openYearRecap` (the one launcher) |
| `recap_slide_view` | `index` (0–20, capped); `kind` (`RecapSlideKind` name: `intro`, `guess`, `map`, …); `ms_viewed` bucket (`lt_1s`, `1_3s`, `3_6s`, `6_10s`, `10s_plus`); `skipped` (`true` / `false`) | `RecapPlayer.onSlideViewed`, when each slide leaves the screen |
| `recap_complete` | none | `RecapPlayer.onComplete`, once, when the last slide is reached |
| `recap_share` | `kind` (the shared slide's kind, or `all` for Share all); `persona` (`TravellerPersona.id`) | Year in Travel screen, after the share sheet returns |
| `recap_guess` | `delta` (`exact`, `under`, `over`) | M349 guess slide (API ready, `RecapAnalytics.recapGuess`) |

`skipped` is true when the user moves on (tap, Next) or closes before the
slide's timer finished, or skips an interactive slide without answering.
Going back is never a skip. With VoiceOver / TalkBack nothing auto-advances,
so only unanswered interactive slides count as skipped there.

### Funnel

open → slide views → complete → share:

1. `recap_open` users (split by `source`, `so_far`).
2. Of those, users with `recap_slide_view` at each `index` (drop-off curve).
3. `recap_complete` / `recap_open` = **completion rate**.
4. `recap_share` / `recap_open` = **share rate**, split by `persona` and
   `kind`.

### Success measures and guard rails

- **Completion rate** (reached the last slide). Primary for the timing test.
- **Share rate per persona.** The gap between the top and bottom persona
  should shrink against the M339 baseline.
- **7-day return after viewing** (`session_start` 1 hour–7 days after
  `recap_open`) and **scans in the following week** (`scan_completed`).
- **Guard rail: skip rate per slide.** `skipped = true` / all
  `recap_slide_view` for that `kind`. **Any slide kind skipped by more than
  50 % is reworked** (or dropped from the script).
- **Guard rail:** share cards never include unpicked photos (checked in
  review and tests, not analytics).

### Recap experiments

Both defaults are today's behaviour (`kExperimentRemoteConfigDefaults`), and
both variants are set as user properties with the other `exp_*` keys.

- **`exp_recap_guess`** (`on` control/default, `off`): whether the recap asks
  "guess how many countries" before it tells (M349 reads
  `recapGuessEnabledProvider`). Hypothesis: asking first raises completion
  and share rate. Extra metric: `recap_guess` delta mix; guard rail: skip
  rate of the `guess` slide.
- **`exp_recap_slide_ms`** (`control` default, `4000`, `6000`): forces the
  slide length (map +2 s). `control` leaves the `recap_slide_ms` tuning key
  (default 5000) in charge. Hypothesis: shorter slides raise completion
  without raising per-slide skip rate; longer ones lower skips but cost
  completion. Primary: completion rate; guard rail: per-slide skip rate.

The recap is seasonal (late December into January), so run these for the
whole season rather than the 14-day minimum, and read them per `so_far`.

**Skip rate per slide (BigQuery):**

```sql
SELECT
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'kind') AS kind,
  COUNTIF((SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'skipped') = 'true')
    / COUNT(*) AS skip_rate,
  COUNT(*) AS views
FROM `PROJECT.analytics_XXXX.events_*`
WHERE event_name = 'recap_slide_view'
  AND _TABLE_SUFFIX BETWEEN '20261215' AND '20270131'
GROUP BY kind
ORDER BY skip_rate DESC;
```

## Results

_No experiment has run yet._

- Celebration tiers: —
- Next-goal ranking: —
- Quokka guide: —
- Recap guess: —
- Recap slide timing: —
