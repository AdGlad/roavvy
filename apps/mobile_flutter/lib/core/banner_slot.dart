import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One banner slot per screen (M364, ADR-199: "one banner, one
/// notification").
///
/// A screen lists its banners in [priority] order (first wins). Each frame
/// the screen works out which banners *could* show ([pick]'s `eligible`) and
/// the slot returns the single one that does. A banner the user dismissed
/// rests for its [cooldowns] entry before it may take the slot again.
///
/// Pure: no Flutter, no storage. Dismissal times live in
/// [BannerDismissalsNotifier].
class BannerSlot<T extends Enum> {
  const BannerSlot({required this.priority, this.cooldowns = const {}});

  /// Highest priority first.
  final List<T> priority;

  /// How long a dismissed banner stays out of the slot. Banners not listed
  /// have no cooldown (their own dismissal rules, if any, apply).
  final Map<T, Duration> cooldowns;

  /// True when [banner] was dismissed less than its cooldown ago.
  bool isCoolingDown(T banner, DateTime? dismissedAt, DateTime now) {
    final cooldown = cooldowns[banner];
    if (cooldown == null || dismissedAt == null) return false;
    return now.difference(dismissedAt) < cooldown;
  }

  /// The one banner to show: the highest-priority [eligible] banner that is
  /// not cooling down, or null when none.
  T? pick(
    Set<T> eligible, {
    Map<T, DateTime> dismissedAt = const {},
    required DateTime now,
  }) {
    for (final b in priority) {
      if (!eligible.contains(b)) continue;
      if (isCoolingDown(b, dismissedAt[b], now)) continue;
      return b;
    }
    return null;
  }
}

/// Clock for banner cooldowns; overridden in tests.
final bannerClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// When each banner of one screen was last dismissed, persisted in
/// shared_preferences (`banner_slot_v1:<screen>:<banner>` → epoch ms) so
/// cooldowns survive restarts. Local only; never synced.
class BannerDismissalsNotifier<T extends Enum>
    extends StateNotifier<Map<T, DateTime>> {
  BannerDismissalsNotifier({
    required this.screen,
    required List<T> values,
    DateTime Function()? clock,
    Future<SharedPreferences> Function()? prefs,
  }) : _values = values,
       _clock = clock ?? DateTime.now,
       _prefs = prefs ?? SharedPreferences.getInstance,
       super(const {}) {
    _load();
  }

  final String screen;
  final List<T> _values;
  final DateTime Function() _clock;
  final Future<SharedPreferences> Function() _prefs;

  String _key(T banner) => 'banner_slot_v1:$screen:${banner.name}';

  Future<void> _load() async {
    try {
      final p = await _prefs();
      final loaded = <T, DateTime>{};
      for (final b in _values) {
        final ms = p.getInt(_key(b));
        if (ms != null) loaded[b] = DateTime.fromMillisecondsSinceEpoch(ms);
      }
      if (mounted && loaded.isNotEmpty) state = {...loaded, ...state};
    } catch (_) {
      // Storage unavailable: no cooldowns, banners behave as before.
    }
  }

  /// Records that the user dismissed [banner] now; it rests for its
  /// cooldown.
  Future<void> dismiss(T banner) async {
    final now = _clock();
    state = {...state, banner: now};
    try {
      final p = await _prefs();
      await p.setInt(_key(banner), now.millisecondsSinceEpoch);
    } catch (_) {}
  }
}
