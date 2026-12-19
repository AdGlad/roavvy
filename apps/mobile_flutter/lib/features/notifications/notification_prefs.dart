import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_kind.dart';

// M366 (ADR-199): the user's notification settings.

/// Per-type switches and quiet hours. Defaults follow the M355–M370 plan:
/// memories on, challenge off until opted in after the first play, recap on,
/// scan nudge on, shop off (order updates only), achievements on; quiet hours
/// 21:00–08:00 local.
class NotificationPrefs {
  const NotificationPrefs({
    this.memories = true,
    this.challenge = false,
    this.recap = true,
    this.scanNudge = true,
    this.shop = false,
    this.achievements = true,
    this.quietHoursOn = true,
    this.quietStartMinutes = 21 * 60,
    this.quietEndMinutes = 8 * 60,
  });

  static const defaults = NotificationPrefs();

  final bool memories;
  final bool challenge;
  final bool recap;
  final bool scanNudge;

  /// Order updates only (never promotions).
  final bool shop;
  final bool achievements;

  final bool quietHoursOn;

  /// Minutes after local midnight. The window is [start, end); when start is
  /// after end it runs across midnight. Equal values mean no quiet hours.
  final int quietStartMinutes;
  final int quietEndMinutes;

  bool allows(NotificationKind kind) => switch (kind) {
    NotificationKind.orderUpdate => shop,
    NotificationKind.memory => memories,
    NotificationKind.challenge => challenge,
    NotificationKind.recap => recap,
    NotificationKind.scanNudge => scanNudge,
    NotificationKind.achievement => achievements,
  };

  NotificationPrefs withKind(NotificationKind kind, bool on) => copyWith(
    memories: kind == NotificationKind.memory ? on : null,
    challenge: kind == NotificationKind.challenge ? on : null,
    recap: kind == NotificationKind.recap ? on : null,
    scanNudge: kind == NotificationKind.scanNudge ? on : null,
    shop: kind == NotificationKind.orderUpdate ? on : null,
    achievements: kind == NotificationKind.achievement ? on : null,
  );

  NotificationPrefs copyWith({
    bool? memories,
    bool? challenge,
    bool? recap,
    bool? scanNudge,
    bool? shop,
    bool? achievements,
    bool? quietHoursOn,
    int? quietStartMinutes,
    int? quietEndMinutes,
  }) => NotificationPrefs(
    memories: memories ?? this.memories,
    challenge: challenge ?? this.challenge,
    recap: recap ?? this.recap,
    scanNudge: scanNudge ?? this.scanNudge,
    shop: shop ?? this.shop,
    achievements: achievements ?? this.achievements,
    quietHoursOn: quietHoursOn ?? this.quietHoursOn,
    quietStartMinutes: quietStartMinutes ?? this.quietStartMinutes,
    quietEndMinutes: quietEndMinutes ?? this.quietEndMinutes,
  );

  /// Whether local wall-clock [t] falls in quiet hours.
  bool isQuiet(DateTime t) {
    if (!quietHoursOn || quietStartMinutes == quietEndMinutes) return false;
    final m = t.hour * 60 + t.minute;
    if (quietStartMinutes < quietEndMinutes) {
      return m >= quietStartMinutes && m < quietEndMinutes;
    }
    return m >= quietStartMinutes || m < quietEndMinutes;
  }

  @override
  bool operator ==(Object other) =>
      other is NotificationPrefs &&
      other.memories == memories &&
      other.challenge == challenge &&
      other.recap == recap &&
      other.scanNudge == scanNudge &&
      other.shop == shop &&
      other.achievements == achievements &&
      other.quietHoursOn == quietHoursOn &&
      other.quietStartMinutes == quietStartMinutes &&
      other.quietEndMinutes == quietEndMinutes;

  @override
  int get hashCode => Object.hash(
    memories,
    challenge,
    recap,
    scanNudge,
    shop,
    achievements,
    quietHoursOn,
    quietStartMinutes,
    quietEndMinutes,
  );
}

/// Reads and writes [NotificationPrefs] in SharedPreferences. Keys that were
/// never written fall back to the defaults.
class NotificationPrefsStore {
  const NotificationPrefsStore();

  static const _prefix = 'notif_prefs:';
  static String _kindKey(NotificationKind k) => '$_prefix${k.name}';
  static const _quietOnKey = '${_prefix}quietOn';
  static const _quietStartKey = '${_prefix}quietStart';
  static const _quietEndKey = '${_prefix}quietEnd';

  /// Set once the user has answered (or the app has asked) the challenge
  /// reminder opt-in after the first play.
  static const challengeAskedKey = '${_prefix}challengeAsked';

  Future<NotificationPrefs> load() async {
    final p = await SharedPreferences.getInstance();
    const d = NotificationPrefs.defaults;
    bool kind(NotificationKind k) => p.getBool(_kindKey(k)) ?? d.allows(k);
    return NotificationPrefs(
      memories: kind(NotificationKind.memory),
      challenge: kind(NotificationKind.challenge),
      recap: kind(NotificationKind.recap),
      scanNudge: kind(NotificationKind.scanNudge),
      shop: kind(NotificationKind.orderUpdate),
      achievements: kind(NotificationKind.achievement),
      quietHoursOn: p.getBool(_quietOnKey) ?? d.quietHoursOn,
      quietStartMinutes: p.getInt(_quietStartKey) ?? d.quietStartMinutes,
      quietEndMinutes: p.getInt(_quietEndKey) ?? d.quietEndMinutes,
    );
  }

  Future<void> save(NotificationPrefs prefs) async {
    final p = await SharedPreferences.getInstance();
    for (final k in NotificationKind.values) {
      await p.setBool(_kindKey(k), prefs.allows(k));
    }
    await p.setBool(_quietOnKey, prefs.quietHoursOn);
    await p.setInt(_quietStartKey, prefs.quietStartMinutes);
    await p.setInt(_quietEndKey, prefs.quietEndMinutes);
  }

  /// Whether the challenge reminder opt-in has been offered (M359 asks after
  /// the first play).
  Future<bool> challengeOptInAsked() async =>
      (await SharedPreferences.getInstance()).getBool(challengeAskedKey) ??
      false;

  /// Records the answer to the challenge reminder opt-in.
  Future<void> answerChallengeOptIn(bool optIn) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(challengeAskedKey, true);
    await p.setBool(_kindKey(NotificationKind.challenge), optIn);
  }
}

final notificationPrefsStoreProvider = Provider<NotificationPrefsStore>(
  (_) => const NotificationPrefsStore(),
);

/// The current settings; [NotificationPrefsNotifier.set] saves them.
final notificationPrefsProvider =
    AsyncNotifierProvider<NotificationPrefsNotifier, NotificationPrefs>(
      NotificationPrefsNotifier.new,
    );

class NotificationPrefsNotifier extends AsyncNotifier<NotificationPrefs> {
  @override
  Future<NotificationPrefs> build() =>
      ref.read(notificationPrefsStoreProvider).load();

  Future<void> set(NotificationPrefs prefs) async {
    state = AsyncData(prefs);
    await ref.read(notificationPrefsStoreProvider).save(prefs);
  }
}
