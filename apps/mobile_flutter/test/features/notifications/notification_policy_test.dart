// M366 (ADR-199): one notification policy: per-type settings, quiet hours,
// one a day by priority, nothing in the foreground.
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/notifications/notification_kind.dart';
import 'package:mobile_flutter/features/notifications/notification_policy.dart';
import 'package:mobile_flutter/features/notifications/notification_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSink implements NotificationSink {
  final shown = <int>[];
  final scheduled = <int, DateTime>{};
  final cancelled = <int>[];

  @override
  Future<void> show(NotificationRequest r) async => shown.add(r.id);

  @override
  Future<void> schedule(NotificationRequest r, DateTime at) async =>
      scheduled[r.id] = at;

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }
}

NotificationRequest req(
  int id,
  NotificationKind kind, {
  DateTime? at,
  NotificationTarget target = const ScanTarget(),
}) => NotificationRequest(
  id: id,
  kind: kind,
  title: 't$id',
  body: 'b$id',
  at: at,
  target: target,
);

const allOn = NotificationPrefs(challenge: true, shop: true);

void main() {
  group('planNotifications', () {
    final now = DateTime(2026, 12, 18, 10);

    test('cap: one per local day, the earliest of equals', () {
      final plan = planNotifications(
        requests: [
          req(201, NotificationKind.memory, at: DateTime(2026, 12, 19, 12)),
          req(200, NotificationKind.memory, at: DateTime(2026, 12, 19, 9)),
          req(202, NotificationKind.memory, at: DateTime(2026, 12, 20, 9)),
        ],
        prefs: allOn,
        now: now,
      );
      expect(plan.keys.toSet(), {200, 202});
    });

    test('priority: order > memory > challenge > recap > nudge > badges', () {
      final day = DateTime(2026, 12, 19, 10);
      final all = [
        req(1, NotificationKind.achievement, at: day),
        req(2, NotificationKind.scanNudge, at: day),
        req(3, NotificationKind.recap, at: day),
        req(4, NotificationKind.challenge, at: day),
        req(5, NotificationKind.memory, at: day.add(const Duration(hours: 5))),
        req(6, NotificationKind.orderUpdate, at: day),
      ];
      final expected = [6, 5, 4, 3, 2, 1];
      for (var i = 0; i < expected.length; i++) {
        final remaining = all.where((r) => !expected.take(i).contains(r.id));
        final plan = planNotifications(
          requests: remaining,
          prefs: allOn,
          now: now,
        );
        expect(plan.keys, [expected[i]]);
      }
    });

    test('per-type off: dropped', () {
      final plan = planNotifications(
        requests: [
          req(200, NotificationKind.memory, at: DateTime(2026, 12, 19, 9)),
          req(2, NotificationKind.scanNudge, at: DateTime(2026, 12, 19, 11)),
        ],
        prefs: allOn.copyWith(memories: false),
        now: now,
      );
      expect(plan.keys, [2]);
    });

    test('a used day is skipped; past requests are skipped', () {
      final plan = planNotifications(
        requests: [
          req(200, NotificationKind.memory, at: DateTime(2026, 12, 19, 9)),
          req(201, NotificationKind.memory, at: DateTime(2026, 12, 17, 9)),
        ],
        prefs: allOn,
        now: now,
        usedDays: {'2026-12-19'},
      );
      expect(plan, isEmpty);
    });
  });

  group('quiet hours', () {
    const p = NotificationPrefs.defaults; // 21:00–08:00

    test('across midnight', () {
      expect(p.isQuiet(DateTime(2026, 1, 1, 20, 59)), isFalse);
      expect(p.isQuiet(DateTime(2026, 1, 1, 21)), isTrue);
      expect(p.isQuiet(DateTime(2026, 1, 1, 23, 59)), isTrue);
      expect(p.isQuiet(DateTime(2026, 1, 2, 0, 30)), isTrue);
      expect(p.isQuiet(DateTime(2026, 1, 2, 7, 59)), isTrue);
      expect(p.isQuiet(DateTime(2026, 1, 2, 8)), isFalse);
    });

    test('same-day window and off', () {
      const day = NotificationPrefs(
        quietStartMinutes: 13 * 60,
        quietEndMinutes: 15 * 60,
      );
      expect(day.isQuiet(DateTime(2026, 1, 1, 14)), isTrue);
      expect(day.isQuiet(DateTime(2026, 1, 1, 22)), isFalse);
      expect(
        adjustForQuietHours(
          DateTime(2026, 1, 1, 14),
          DateTime(2026, 1, 1),
          day,
        ),
        DateTime(2026, 1, 1, 15),
      );
      final off = p.copyWith(quietHoursOn: false);
      expect(off.isQuiet(DateTime(2026, 1, 1, 23)), isFalse);
    });

    test('evening is pulled back before quiet hours when still ahead', () {
      expect(
        adjustForQuietHours(
          DateTime(2026, 1, 1, 22, 30),
          DateTime(2026, 1, 1, 10),
          p,
        ),
        DateTime(2026, 1, 1, 20),
      );
    });

    test('evening too late moves to the next morning', () {
      expect(
        adjustForQuietHours(
          DateTime(2026, 1, 1, 22, 30),
          DateTime(2026, 1, 1, 20, 30),
          p,
        ),
        DateTime(2026, 1, 2, 8),
      );
    });

    test('early morning moves to the end of quiet hours', () {
      expect(
        adjustForQuietHours(
          DateTime(2026, 1, 2, 6),
          DateTime(2026, 1, 1, 10),
          p,
        ),
        DateTime(2026, 1, 2, 8),
      );
    });
  });

  group('NotificationPolicy', () {
    late FakeSink sink;
    late DateTime now;
    late bool foreground;
    late NotificationPrefs prefs;

    NotificationPolicy make() => NotificationPolicy(
      sink: sink,
      loadPrefs: () async => prefs,
      isForeground: () => foreground,
      clock: () => now,
    );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      sink = FakeSink();
      now = DateTime(2026, 12, 18, 10);
      foreground = false;
      prefs = allOn;
    });

    test('a higher priority request evicts the day; cancel restores', () async {
      final policy = make();
      final day = DateTime(2026, 12, 20, 11);
      await policy.schedule(req(0, NotificationKind.scanNudge, at: day));
      expect(sink.scheduled.keys, [0]);
      await policy.schedule(req(200, NotificationKind.memory, at: day));
      expect(sink.scheduled.keys, [200]);
      expect(sink.cancelled, contains(0));
      await policy.cancel(200);
      expect(sink.scheduled.keys, [0]);
    });

    test('switching a type off and on reconciles', () async {
      final policy = make();
      await policy.schedule(
        req(200, NotificationKind.memory, at: DateTime(2026, 12, 20, 9)),
      );
      prefs = prefs.copyWith(memories: false);
      await policy.reconcile();
      expect(sink.scheduled, isEmpty);
      prefs = prefs.copyWith(memories: true);
      await policy.reconcile();
      expect(sink.scheduled.keys, [200]);
    });

    test('foreground: an immediate notification is not shown', () async {
      foreground = true;
      final policy = make();
      final sent = await policy.notify(req(1001, NotificationKind.achievement));
      expect(sent, isFalse);
      expect(sink.shown, isEmpty);
      expect(sink.scheduled, isEmpty);
    });

    test('immediate: shown once a day, then the day is used', () async {
      final policy = make();
      await policy.schedule(
        req(0, NotificationKind.scanNudge, at: DateTime(2026, 12, 18, 15)),
      );
      expect(sink.scheduled.keys, [0]);
      expect(
        await policy.notify(req(1001, NotificationKind.achievement)),
        isFalse,
        reason: 'the nudge outranks badges today',
      );
      expect(
        await policy.notify(req(3001, NotificationKind.orderUpdate)),
        isTrue,
      );
      expect(sink.shown, [3001]);
      expect(sink.scheduled, isEmpty, reason: "today's nudge gave way");
      expect(
        await policy.notify(req(3002, NotificationKind.orderUpdate)),
        isFalse,
        reason: 'max one a day',
      );
    });

    test('immediate during quiet hours is deferred to the morning', () async {
      now = DateTime(2026, 12, 18, 22);
      final policy = make();
      final sent = await policy.notify(req(1001, NotificationKind.achievement));
      expect(sent, isFalse);
      expect(sink.scheduled, {1001: DateTime(2026, 12, 19, 8)});
    });

    test('a delivered scheduled notification uses its day', () async {
      final policy = make();
      await policy.schedule(
        req(5, NotificationKind.challenge, at: DateTime(2026, 12, 18, 20)),
      );
      now = DateTime(2026, 12, 18, 20, 30);
      expect(
        await policy.notify(req(3001, NotificationKind.orderUpdate)),
        isFalse,
      );
    });

    test('state persists across instances', () async {
      final first = make();
      await first.schedule(
        req(200, NotificationKind.memory, at: DateTime(2026, 12, 20, 9)),
      );
      final second = make();
      await second.schedule(
        req(0, NotificationKind.scanNudge, at: DateTime(2026, 12, 20, 11)),
      );
      expect(second.scheduledForTest.keys, [200]);
    });

    test('memory batch replacement clears old slots', () async {
      final policy = make();
      await policy.replaceKind(
        NotificationKind.memory,
        [req(200, NotificationKind.memory, at: DateTime(2026, 12, 20, 9))],
        clearIds: [200, 201, 202],
      );
      expect(sink.scheduled.keys, [200]);
      expect(sink.cancelled, containsAll([201, 202]));
    });
  });

  group('deep links', () {
    test('each target round-trips through its payload', () {
      const targets = <NotificationTarget>[
        CountryTarget('JP'),
        RecapTarget(2026),
        ChallengeTarget(),
        ScanTarget(),
        BadgeTarget('countries_10'),
        BadgeTarget(null),
        OrderTarget('ord_1'),
        OrderTarget(null),
      ];
      for (final t in targets) {
        expect(NotificationTarget.fromPayload(t.payload), t, reason: t.payload);
      }
      expect(const CountryTarget('JP').payload, 'memoryPulse:country:JP');
      expect(const RecapTarget(2026).payload, 'yearInReview:2026');
      expect(const ChallengeTarget().payload, 'challenge:daily');
      expect(NotificationTarget.fromPayload('tab:map'), isNull);
    });
  });
}
