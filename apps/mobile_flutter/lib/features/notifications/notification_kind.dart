// M366 (ADR-199): notification types, their daily-cap priority and the deep
// link each one carries.

/// A notification type. Declaration order is the daily-cap priority: when two
/// want the same local day, the earlier one wins (order update > memory >
/// challenge > recap > scan nudge > achievements).
enum NotificationKind {
  /// "Your tee has shipped". Governed by the Shop switch (order updates only).
  orderUpdate,

  /// "Two years ago today: Kyoto".
  memory,

  /// Heritage / Daily Challenge reminder.
  challenge,

  /// Year in Travel recap.
  recap,

  /// "Back from anywhere since Japan in October?"
  scanNudge,

  /// New badges after a background scan.
  achievement;

  /// Lower is more important.
  int get priority => index;

  /// Stable name used in persisted state.
  static NotificationKind? parse(String? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

/// Where a tapped notification takes the user. [payload] is what the OS
/// carries; [NotificationTarget.fromPayload] reads it back.
sealed class NotificationTarget {
  const NotificationTarget();

  String get payload;

  /// Parses a payload, including the formats older builds scheduled.
  /// Returns null when unrecognised.
  static NotificationTarget? fromPayload(String? payload) {
    if (payload == null) return null;
    if (payload.startsWith('memoryPulse:country:')) {
      final code = payload.substring(20);
      return code.isEmpty ? null : CountryTarget(code);
    }
    if (payload.startsWith('yearInReview:')) {
      final year = int.tryParse(payload.substring(13));
      return year == null ? null : RecapTarget(year);
    }
    if (payload == ChallengeTarget.kPayload) return const ChallengeTarget();
    if (payload == ScanTarget.kPayload) return const ScanTarget();
    if (payload.startsWith(BadgeTarget.kPrefix)) {
      final id = payload.substring(BadgeTarget.kPrefix.length);
      return BadgeTarget(id.isEmpty ? null : id);
    }
    if (payload.startsWith(OrderTarget.kPrefix)) {
      final id = payload.substring(OrderTarget.kPrefix.length);
      return OrderTarget(id.isEmpty ? null : id);
    }
    return null;
  }
}

/// A country's profile (memories).
class CountryTarget extends NotificationTarget {
  const CountryTarget(this.countryCode);
  final String countryCode;
  @override
  String get payload => 'memoryPulse:country:$countryCode';
  @override
  bool operator ==(Object other) =>
      other is CountryTarget && other.countryCode == countryCode;
  @override
  int get hashCode => countryCode.hashCode;
}

/// The Year in Travel recap for [year].
class RecapTarget extends NotificationTarget {
  const RecapTarget(this.year);
  final int year;
  @override
  String get payload => 'yearInReview:$year';
  @override
  bool operator ==(Object other) => other is RecapTarget && other.year == year;
  @override
  int get hashCode => year.hashCode;
}

/// Today's Daily Challenge. Same payload as the M355 streak reminder.
class ChallengeTarget extends NotificationTarget {
  const ChallengeTarget();
  static const kPayload = 'challenge:daily';
  @override
  String get payload => kPayload;
  @override
  bool operator ==(Object other) => other is ChallengeTarget;
  @override
  int get hashCode => kPayload.hashCode;
}

/// Starts a scan.
class ScanTarget extends NotificationTarget {
  const ScanTarget();
  static const kPayload = 'scan:open';
  @override
  String get payload => kPayload;
  @override
  bool operator ==(Object other) => other is ScanTarget;
  @override
  int get hashCode => kPayload.hashCode;
}

/// One badge ([badgeId]) or, with null, the badge shelf.
class BadgeTarget extends NotificationTarget {
  const BadgeTarget(this.badgeId);
  static const kPrefix = 'badge:';
  final String? badgeId;
  @override
  String get payload => '$kPrefix${badgeId ?? ''}';
  @override
  bool operator ==(Object other) =>
      other is BadgeTarget && other.badgeId == badgeId;
  @override
  int get hashCode => Object.hash(kPrefix, badgeId);
}

/// One order ([orderId]) or, with null, the orders list.
class OrderTarget extends NotificationTarget {
  const OrderTarget(this.orderId);
  static const kPrefix = 'order:';
  final String? orderId;
  @override
  String get payload => '$kPrefix${orderId ?? ''}';
  @override
  bool operator ==(Object other) =>
      other is OrderTarget && other.orderId == orderId;
  @override
  int get hashCode => Object.hash(kPrefix, orderId);
}
