/// The shell's tabs, addressed by name (ADR-052, ADR-180).
///
/// Notifications and deep links name a tab (`tab:stats`) rather than an index,
/// because the set of visible tabs depends on whether commerce is built in:
/// with commerce off there is no Shop and Play moves up one place.
enum AppTab {
  map,
  journey,
  stats,
  shop,
  play,

  /// M365 (`ux_v3_structure`): the profile tab that replaces Stats. Last in
  /// the enum so legacy index payloads keep their meaning.
  you;

  /// Notification payload for this tab, e.g. `tab:stats`.
  String get payload => 'tab:$name';

  /// Parses the part after `tab:`. Accepts a tab name, or a legacy index from
  /// the five-tab layout (0 Map · 1 Journey · 2 Stats · 3 Shop · 4 Play) for
  /// notifications scheduled by older builds. Returns null if unrecognised.
  static AppTab? parse(String value) {
    for (final t in AppTab.values) {
      if (t.name == value) return t;
    }
    final i = int.tryParse(value);
    if (i == null || i < 0 || i >= _kLegacyTabCount) return null;
    return AppTab.values[i];
  }

  static const _kLegacyTabCount = 5;

  /// Parses a full `tab:<x>` payload, or returns null.
  static AppTab? fromPayload(String? payload) {
    if (payload == null || !payload.startsWith('tab:')) return null;
    return parse(payload.substring(4));
  }

  /// The tabs shown in the shell, in order. Shop only exists with commerce.
  ///
  /// With [you] (M365, `ux_v3_structure`): Map · Journey · Play · (Tees) ·
  /// You. You replaces Stats and is always last.
  static List<AppTab> visible({required bool commerce, bool you = false}) =>
      you
          ? [
            AppTab.map,
            AppTab.journey,
            AppTab.play,
            if (commerce) AppTab.shop,
            AppTab.you,
          ]
          : [
            for (final t in AppTab.values)
              if (t != AppTab.you && (t != AppTab.shop || commerce)) t,
          ];

  /// [requested] if it is visible, otherwise Map. Stats and You stand in for
  /// each other (M365): `tab:stats` from older notifications opens You when
  /// [you] is on, and You opens Stats when it is off.
  static AppTab resolve(
    AppTab requested, {
    required bool commerce,
    bool you = false,
  }) {
    final r = switch (requested) {
      AppTab.stats when you => AppTab.you,
      AppTab.you when !you => AppTab.stats,
      _ => requested,
    };
    return visible(commerce: commerce, you: you).contains(r) ? r : AppTab.map;
  }
}
