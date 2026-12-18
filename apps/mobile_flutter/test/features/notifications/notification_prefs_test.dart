// M366: notification settings persistence, defaults and scan nudge copy.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/app_tab.dart';
import 'package:mobile_flutter/features/notifications/notification_kind.dart';
import 'package:mobile_flutter/features/notifications/notification_prefs.dart';
import 'package:mobile_flutter/features/notifications/scan_nudge_copy.dart';
import 'package:mobile_flutter/features/settings/notification_settings_screen.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

TripRecord trip(String code, DateTime ended) => TripRecord(
  id: '$code-$ended',
  countryCode: code,
  startedOn: ended.subtract(const Duration(days: 5)),
  endedOn: ended,
  photoCount: 10,
  isManual: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('NotificationPrefsStore', () {
    test('defaults follow the plan', () async {
      final p = await const NotificationPrefsStore().load();
      expect(p, NotificationPrefs.defaults);
      expect(p.allows(NotificationKind.memory), isTrue);
      expect(p.allows(NotificationKind.challenge), isFalse);
      expect(p.allows(NotificationKind.recap), isTrue);
      expect(p.allows(NotificationKind.scanNudge), isTrue);
      expect(p.allows(NotificationKind.orderUpdate), isFalse);
      expect(p.allows(NotificationKind.achievement), isTrue);
      expect(p.quietStartMinutes, 21 * 60);
      expect(p.quietEndMinutes, 8 * 60);
    });

    test('save and load round-trip', () async {
      const store = NotificationPrefsStore();
      final changed = NotificationPrefs.defaults
          .withKind(NotificationKind.memory, false)
          .withKind(NotificationKind.orderUpdate, true)
          .copyWith(quietStartMinutes: 22 * 60 + 30, quietHoursOn: false);
      await store.save(changed);
      expect(await store.load(), changed);
    });

    test('challenge opt-in after first play', () async {
      const store = NotificationPrefsStore();
      expect(await store.challengeOptInAsked(), isFalse);
      await store.answerChallengeOptIn(true);
      expect(await store.challengeOptInAsked(), isTrue);
      expect((await store.load()).challenge, isTrue);
    });
  });

  group('scanNudgeCopy', () {
    final now = DateTime(2026, 12, 18);

    test('names the last trip', () {
      final c = scanNudgeCopy([
        trip('FR', DateTime(2026, 6, 3)),
        trip('JP', DateTime(2026, 10, 12)),
      ], now);
      expect(c.title, 'Back from anywhere since Japan in October?');
    });

    test('adds the year for an earlier year', () {
      final c = scanNudgeCopy([trip('JP', DateTime(2025, 10, 12))], now);
      expect(c.title, 'Back from anywhere since Japan in October 2025?');
    });

    test('falls back to generic copy', () {
      expect(scanNudgeCopy(const [], now), kGenericScanNudge);
      expect(
        scanNudgeCopy([trip('ZZ', DateTime(2026, 10, 1))], now),
        kGenericScanNudge,
      );
    });
  });

  group('payload routing', () {
    final s = NotificationService.instance;
    tearDown(() {
      s.pendingTab.value = null;
      s.pendingBadgeId.value = null;
      s.pendingOrderId.value = null;
      s.pendingScan.value = false;
    });

    test('badge opens Stats with the badge id', () {
      s.handlePayload(const BadgeTarget('countries_10').payload);
      expect(s.pendingTab.value, AppTab.stats);
      expect(s.pendingBadgeId.value, 'countries_10');
    });

    test('order and scan', () {
      s.handlePayload(const OrderTarget('ord_1').payload);
      expect(s.pendingOrderId.value, 'ord_1');
      s.handlePayload(const ScanTarget().payload);
      expect(s.pendingScan.value, isTrue);
    });

    test('memory and recap keep their formats', () {
      s.handlePayload(const CountryTarget('JP').payload);
      expect(s.pendingMemoryCountryCode.value, 'JP');
      s.pendingMemoryCountryCode.value = null;
      s.handlePayload(const RecapTarget(2026).payload);
      expect(s.pendingYearInReviewYear.value, 2026);
      s.pendingYearInReviewYear.value = null;
      s.handlePayload(const ChallengeTarget().payload);
      expect(s.pendingDailyChallenge.value, isTrue);
      s.pendingDailyChallenge.value = false;
    });
  });

  group('NotificationSettingsScreen', () {
    Future<void> pump(WidgetTester tester, {bool commerce = false}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [commerceEnabledProvider.overrideWithValue(commerce)],
          child: MaterialApp(
            home: NotificationSettingsScreen(onSendTest: () async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('switches show examples and persist', (tester) async {
      await pump(tester);
      expect(find.text('“Two years ago today: Kyoto”'), findsOneWidget);
      expect(find.byKey(const Key('notif-orderUpdate')), findsNothing);
      await tester.tap(find.byKey(const Key('notif-challenge')));
      await tester.pumpAndSettle();
      final p = await tester.runAsync(
        () => const NotificationPrefsStore().load(),
      );
      expect(p!.challenge, isTrue);
    });

    testWidgets('order updates row only with commerce', (tester) async {
      await pump(tester, commerce: true);
      expect(find.byKey(const Key('notif-orderUpdate')), findsOneWidget);
    });

    testWidgets('send a test', (tester) async {
      await pump(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('notif-send-test')),
        200,
      );
      await tester.tap(find.byKey(const Key('notif-send-test')));
      await tester.pumpAndSettle();
      expect(find.text('Test sent. Watch for it.'), findsOneWidget);
    });
  });
}
