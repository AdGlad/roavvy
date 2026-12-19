// One name, one voice (M374, ADR-200, flag `heritage_v2`): the game is
// "Heritage Daily" everywhere the player sees it. Code identifiers keep their
// old names. With the flag off every helper returns the old copy.

/// The game's one user-facing name.
const kHeritageDailyName = 'Heritage Daily';

/// The challenge screen title, the Map chip and the notification title.
String heritageGameName({required bool v2}) =>
    v2 ? kHeritageDailyName : 'Daily Challenge';

/// The Play hub card title.
String heritagePlayHubTitle({required bool v2}) =>
    v2 ? kHeritageDailyName : "Today's Heritage site";

/// The Journey side-quest pill's VoiceOver name.
String heritageSideQuestName({required bool v2}) =>
    v2 ? kHeritageDailyName : 'Heritage Challenge';

/// The stats screen title.
String heritageStatsTitle({required bool v2}) =>
    v2 ? '$kHeritageDailyName stats' : 'Your Stats';

/// The share sheet title.
String heritageShareSheetTitle({required bool v2}) =>
    v2 ? 'Share your $kHeritageDailyName' : 'Share your Heritage day';

/// The first line of the text share: "Roavvy · Heritage Daily #203".
String heritageShareHeadline(int challengeNumber, {required bool v2}) =>
    v2
        ? 'Roavvy · $kHeritageDailyName #$challengeNumber'
        : 'Roavvy Daily #$challengeNumber';

/// The streak-at-risk reminder body.
String heritageStreakReminderBody({required bool v2}) =>
    v2
        ? "Play today's $kHeritageDailyName before midnight."
        : "Play today's Daily Challenge before midnight.";
