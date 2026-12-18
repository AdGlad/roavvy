import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/analytics/app_analytics.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/invite/invite.dart';
import 'package:mobile_flutter/features/share_card/lit_globe_style.dart';
import 'package:mobile_flutter/features/share_card/share_card_sheet.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLogger implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async =>
      events.add((name, parameters));
}

class _StubXpNotifier extends StateNotifier<XpState> implements XpNotifier {
  _StubXpNotifier()
    : super(
        const XpState(
          totalXp: 0,
          level: 1,
          levelLabel: 'Explorer',
          progressFraction: 0,
          xpToNextLevel: 100,
        ),
      );

  @override
  Stream<int> get xpEarned => const Stream.empty();

  @override
  Stream<XpAwarded> get awards => const Stream.empty();

  @override
  Future<void> award(XpEvent event, {String source = 'unknown'}) async {}

  @override
  Future<int> awardOnce({
    required String key,
    required XpReason reason,
    required String source,
    int? amount,
    DateTime? at,
  }) async => 0;

  @override
  Future<int> awardRegionBonuses(
    Iterable<String> unlockedAchievementIds, {
    required String source,
  }) async => 0;
}

/// Asserts an invite message carries the public link and nothing personal.
void _expectNoPii(String text) {
  final urls = RegExp(r'https?://\S+').allMatches(text).map((m) => m[0]);
  expect(urls, [kRoavvyInviteUrl]);
  expect(text, isNot(contains('?')), reason: 'no query/tracking params');
  expect(text, isNot(contains('@')), reason: 'no emails or handles');
  expect(text, isNot(contains('uid')));
  expect(text, isNot(contains('ref=')));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('invite content (M369)', () {
    test('referral text: copy plus the public link, no PII', () {
      final text = inviteFriendsText();
      expect(text, contains('Roavvy'));
      _expectNoPii(text);
    });

    test('companion text names only the trip country', () {
      final text = companionInviteText('Japan');
      expect(
        text,
        'We went to Japan together. '
        'Map your trips with Roavvy: https://www.roavvy.com',
      );
      _expectNoPii(text);
    });

    test('links have no query string', () {
      expect(Uri.parse(kRoavvyInviteUrl).query, isEmpty);
      expect(Uri.parse(kRoavvyAppStoreUrl).query, isEmpty);
    });

    test('invite_shared carries only the source', () async {
      final logger = _FakeLogger();
      await InviteAnalytics(logger).inviteShared(InviteSource.tripCompanion);
      expect(logger.events.single.$1, kEventInviteShared);
      expect(logger.events.single.$2, {'source': 'trip_companion'});
    });

    test('invite_shared is not sent without analytics consent', () async {
      var touched = false;
      final analytics = AppAnalytics(
        analytics: () {
          touched = true;
          return null;
        },
      );
      expect(analytics.isEnabled, isFalse);
      await InviteAnalytics(analytics).inviteShared(InviteSource.you);
      expect(touched, isFalse);
    });
  });

  group('InviteCard (M369)', () {
    Future<_FakeLogger> pump(
      WidgetTester tester, {
      required List<String> sent,
      ShareResultStatus status = ShareResultStatus.success,
    }) async {
      final logger = _FakeLogger();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inviteAnalyticsProvider.overrideWithValue(InviteAnalytics(logger)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: InviteCard(
                send: (text, _) async {
                  sent.add(text);
                  return ShareResult('x', status);
                },
              ),
            ),
          ),
        ),
      );
      return logger;
    }

    testWidgets('shares the referral text and logs the source', (
      tester,
    ) async {
      final sent = <String>[];
      final logger = await pump(tester, sent: sent);
      expect(find.text('Invite friends'), findsOneWidget);
      await tester.tap(find.byKey(const Key('invite-card-share')));
      await tester.pump();
      expect(sent, [inviteFriendsText()]);
      expect(logger.events.single.$2, {'source': 'you'});
    });

    testWidgets('a dismissed share logs nothing', (tester) async {
      final sent = <String>[];
      final logger = await pump(
        tester,
        sent: sent,
        status: ShareResultStatus.dismissed,
      );
      await tester.tap(find.byKey(const Key('invite-card-share')));
      await tester.pump();
      expect(sent, hasLength(1));
      expect(logger.events, isEmpty);
    });
  });

  group('ShareCardSheet invite row (M369)', () {
    Future<void> pump(
      WidgetTester tester, {
      required UxV3Flags flags,
      List<String>? sent,
      _FakeLogger? logger,
    }) async {
      await tester.binding.setSurfaceSize(const Size(430, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveVisitsProvider.overrideWith(
              (ref) async => const <EffectiveVisitedCountry>[],
            ),
            tripListProvider.overrideWith((ref) async => const <TripRecord>[]),
            xpNotifierProvider.overrideWith((_) => _StubXpNotifier()),
            authStateProvider.overrideWith((ref) => Stream.value(null)),
            shareCardStylesProvider.overrideWithValue([
              LitGlobeStyle(const []),
            ]),
            uxV3FlagsProvider.overrideWithValue(flags),
            if (logger != null)
              inviteAnalyticsProvider.overrideWithValue(
                InviteAnalytics(logger),
              ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ShareCardSheet(
                send: (_, __, ___) async {},
                tempDir: () async => Directory.systemTemp.createTemp('card'),
                inviteSend: (text, _) async {
                  sent?.add(text);
                  return const ShareResult('x', ShareResultStatus.success);
                },
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    testWidgets('flag off: no invite row', (tester) async {
      await pump(tester, flags: UxV3Flags.off);
      expect(find.byKey(const Key('share-card-invite')), findsNothing);
    });

    testWidgets('flag on: shares the referral text from share_card', (
      tester,
    ) async {
      final sent = <String>[];
      final logger = _FakeLogger();
      await pump(
        tester,
        flags: const UxV3Flags(structure: true),
        sent: sent,
        logger: logger,
      );
      await tester.tap(find.byKey(const Key('share-card-invite')));
      await tester.pump();
      expect(sent, [inviteFriendsText()]);
      expect(logger.events.single.$2, {'source': 'share_card'});
    });
  });
}
