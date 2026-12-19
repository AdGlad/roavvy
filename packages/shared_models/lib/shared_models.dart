/// Platform-agnostic domain models for Roavvy.
///
/// Zero external dependencies. Consumed by both the Flutter mobile app
/// and (via the `ts/` directory) the Next.js web app.
library shared_models;

export 'src/inferred_country_visit.dart';
export 'src/user_added_country.dart';
export 'src/user_removed_country.dart';
export 'src/effective_visited_country.dart';
export 'src/scan_summary.dart';
export 'src/effective_visit_merge.dart';
export 'src/travel_summary.dart';
export 'src/achievement.dart';
export 'src/continent_map.dart';
export 'src/continent_subregion_map.dart';
export 'src/achievement_engine.dart';
export 'src/achievement_progress.dart';
export 'src/next_goal_engine.dart';
export 'src/photo_date_record.dart';
export 'src/trip_record.dart';
export 'src/trip_inference.dart';
export 'src/region_visit.dart';
export 'src/region.dart';
export 'src/travel_card.dart';
export 'src/artwork_confirmation.dart';
export 'src/mockup_approval.dart';
export 'src/hero_image.dart';
export 'src/hero_scoring_engine.dart';
export 'src/world_heritage_site.dart';
export 'src/daily_challenge.dart';
export 'src/heritage_search.dart';
export 'src/heritage_score.dart';
export 'src/heritage_learning.dart';
export 'src/heritage_stats.dart';
export 'src/heritage_passport.dart';
export 'src/heritage_practice.dart';
export 'src/country_rarity.dart';
export 'src/personal_records.dart'
    hide calendarDate, chronologicalTrips, tripYears;
export 'src/surprise_badges.dart';
export 'src/journey_rewards_diff.dart';
export 'src/travel_seasons.dart';
export 'src/traveller_persona.dart';
export 'src/habit_streak.dart';
export 'src/quest_engine.dart';
export 'src/level_table.dart';
