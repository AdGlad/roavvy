import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/invite/invite.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/share_card/trip_card_style.dart';
import 'package:mobile_flutter/features/share_card/trip_share_sheet.dart';
import 'package:mobile_flutter/features/travel_timeline/trip_detail_sheet.dart';
import 'package:mobile_flutter/features/travel_timeline/trip_photos.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_models/shared_models.dart';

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

  final awarded = <String>[];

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
  }) async {
    awarded.add(key);
    return 30;
  }

  @override
  Future<int> awardRegionBonuses(
    Iterable<String> unlockedAchievementIds, {
    required String source,
  }) async => 0;
}

final _trip = TripRecord(
  id: 'it1',
  countryCode: 'IT',
  startedOn: DateTime.utc(2023, 4, 2),
  endedOn: DateTime.utc(2023, 4, 9),
  photoCount: 20,
  isManual: false,
);

VisitedHeritageSite _site(String id, String cc) => VisitedHeritageSite(
  siteId: id,
  name: 'Site $id',
  countryCode: cc,
  category: 'cultural',
  latitude: 0,
  longitude: 0,
  inscriptionYear: 1980,
  firstSeen: DateTime.utc(2023, 4, 3),
  lastSeen: DateTime.utc(2023, 4, 3),
  photoCount: 1,
  confidence: 'high',
  nearestDistanceKm: 0.2,
);

List<Override> _overrides({
  bool phase2 = true,
  List<String> photos = const [],
  int places = 0,
  List<VisitedHeritageSite> sites = const [],
  bool commerce = false,
  UxV3Flags uxV3 = UxV3Flags.off,
}) => [
  uxV3FlagsProvider.overrideWithValue(uxV3),
  journeyFlagsProvider.overrideWithValue(
    JourneyFlags(phase1: true, phase2: phase2),
  ),
  tripPhotoIdsProvider.overrideWith((ref, trip) async => photos),
  tripPlaceCountProvider.overrideWith((ref, trip) async => places),
  visitedHeritageProvider.overrideWith((ref) async => sites),
  tripListProvider.overrideWith((ref) async => [_trip]),
  commerceBuildProvider.overrideWithValue(commerce),
  commerceRemoteSwitchProvider.overrideWithValue(true),
  xpNotifierProvider.overrideWith((_) => _StubXpNotifier()),
];

Future<void> _open(
  WidgetTester tester,
  List<Override> overrides, {
  bool isFirstVisit = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder:
                            (_) => TripDetailSheet(
                              trip: _trip,
                              isFirstVisit: isFirstVisit,
                            ),
                      ),
                  child: const Text('open'),
                ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

ui.Image _solid() {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(
    const Rect.fromLTWH(0, 0, 8, 8),
    Paint()..color = const Color(0xFF3366FF),
  );
  final p = r.endRecording();
  final img = p.toImageSync(8, 8);
  p.dispose();
  return img;
}

void main() {
  group('trip memory sheet (M333)', () {
    testWidgets('phase 2 off: the original sheet, unchanged', (tester) async {
      await _open(tester, _overrides(phase2: false));
      expect(find.text('View on Map'), findsOneWidget);
      expect(find.byKey(const Key('trip-share-card')), findsNothing);
      expect(find.byKey(const Key('trip-photo-strip')), findsNothing);
    });

    testWidgets('no photos: the flag hero, and the sheet is complete', (
      tester,
    ) async {
      await _open(tester, _overrides());
      expect(find.byKey(const Key('trip-flag-hero')), findsOneWidget);
      expect(find.byKey(const Key('trip-photo-strip')), findsNothing);
      expect(find.text('Italy'), findsOneWidget); // on the hero
      expect(find.text('2–9 Apr 2023'), findsOneWidget);
      expect(find.byKey(const Key('trip-share-card')), findsOneWidget);
      expect(find.byKey(const Key('trip-view-on-map')), findsOneWidget);
      expect(find.byKey(const Key('trip-edit-dates')), findsOneWidget);
    });

    testWidgets('photos: a swipeable strip instead of the flag', (
      tester,
    ) async {
      await _open(tester, _overrides(photos: ['a', 'b', 'c']));
      expect(find.byKey(const Key('trip-photo-strip')), findsOneWidget);
      expect(find.byKey(const Key('trip-flag-hero')), findsNothing);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.byKey(const Key('trip-photo-0')), findsOneWidget);
    });

    testWidgets('stats: nights, photos, places, UNESCO in this country', (
      tester,
    ) async {
      await _open(
        tester,
        _overrides(
          places: 3,
          sites: [_site('1', 'IT'), _site('2', 'IT'), _site('3', 'FR')],
        ),
        isFirstVisit: true,
      );
      String statText(String key) => [
        for (final t in tester.widgetList<Text>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Text),
          ),
        ))
          t.data,
      ].join(' ');
      expect(statText('stat-nights'), '7 nights');
      expect(statText('stat-photos'), '20 photos');
      expect(statText('stat-places'), '3 regions');
      expect(statText('stat-unesco'), '2 UNESCO');
      expect(find.byKey(const Key('trip-first-visit')), findsOneWidget);
    });

    testWidgets('unknown places and no UNESCO are left out', (tester) async {
      await _open(tester, _overrides());
      expect(find.byKey(const Key('stat-nights')), findsOneWidget);
      expect(find.byKey(const Key('stat-places')), findsNothing);
      expect(find.byKey(const Key('stat-unesco')), findsNothing);
      expect(find.byKey(const Key('trip-first-visit')), findsNothing);
    });

    testWidgets('tee row is hidden when commerce is off', (tester) async {
      await _open(tester, _overrides(commerce: false));
      expect(
        find.byKey(const Key('trip-tee-row'), skipOffstage: false),
        findsNothing,
      );
      expect(find.textContaining('Wear this trip'), findsNothing);
    });

    testWidgets('Share trip opens the Trip card with nothing picked', (
      tester,
    ) async {
      await _open(tester, _overrides(photos: ['a', 'b']));
      await tester.tap(find.byKey(const Key('trip-share-card')));
      await tester.pumpAndSettle();
      expect(find.byType(TripShareSheet), findsOneWidget);
      expect(find.text('Add up to 4 photos (optional)'), findsOneWidget);
    });
  });

  group('invite who you travelled with (M369)', () {
    testWidgets('flag off: no invite button, sheet unchanged', (tester) async {
      await _open(tester, _overrides(photos: ['a', 'b']));
      expect(find.byKey(const Key('trip-invite-companion')), findsNothing);
      expect(find.byKey(const Key('trip-share-card')), findsOneWidget);
    });

    testWidgets('flag on: opens the Trip card as an invite, nothing picked', (
      tester,
    ) async {
      await _open(
        tester,
        _overrides(
          photos: ['a', 'b'],
          uxV3: const UxV3Flags(structure: true),
        ),
      );
      await tester.tap(find.byKey(const Key('trip-invite-companion')));
      await tester.pumpAndSettle();
      final sheet = tester.widget<TripShareSheet>(find.byType(TripShareSheet));
      expect(sheet.title, 'Invite who you travelled with');
      expect(sheet.shareText, companionInviteText('Italy'));
      expect(find.text('Add up to 4 photos (optional)'), findsOneWidget);
    });

    testWidgets('only the photos the user picks are loaded and shared', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final loaded = <String>[];
      final sent = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripShareSheet(
              data: TripCardData.fromTrip(_trip),
              assetIds: const ['p0', 'p1', 'p2'],
              title: 'Invite who you travelled with',
              shareText: companionInviteText('Italy'),
              loadPhoto: (id) async {
                loaded.add(id);
                return _solid();
              },
              send: (path, text, _) async {
                sent.add(text);
                return const ShareResult('x', ShareResultStatus.success);
              },
              tempDir: () async => Directory.systemTemp.createTemp('trip'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Invite who you travelled with'), findsOneWidget);
      expect(loaded, isEmpty, reason: 'nothing is loaded before a pick');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('trip-card-pick-1')));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      });
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('trip-card-share')));
        for (var i = 0; i < 40 && sent.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pump();
      expect(loaded, ['p1']);
      expect(sent, [companionInviteText('Italy')]);
    });
  });

  group('TripShareSheet (M333)', () {
    Future<void> pump(
      WidgetTester tester, {
      required List<(String, String)> sent,
      required List<ShareResult> results,
      ShareResultStatus status = ShareResultStatus.success,
      List<String> ids = const ['p0', 'p1', 'p2', 'p3', 'p4'],
    }) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripShareSheet(
              data: TripCardData.fromTrip(_trip),
              assetIds: ids,
              loadPhoto: (_) async => _solid(),
              onShared: results.add,
              send: (path, text, _) async {
                sent.add((path, text));
                return ShareResult('x', status);
              },
              tempDir: () async => Directory.systemTemp.createTemp('trip'),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('picks 1–4 photos in order; a fifth is refused', (
      tester,
    ) async {
      await pump(tester, sent: [], results: []);
      expect(find.text('Add up to 4 photos (optional)'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() async {
          await tester.tap(find.byKey(Key('trip-card-pick-$i')));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        });
        await tester.pump();
      }
      expect(find.text('4 of 4 photos'), findsOneWidget);
      expect(find.text('Pick up to 4 photos.'), findsOneWidget);
      // Unpick one.
      await tester.tap(find.byKey(const Key('trip-card-pick-0')));
      await tester.pump();
      expect(find.text('3 of 4 photos'), findsOneWidget);
    });

    testWidgets('shares a Trip PNG and reports the outcome', (tester) async {
      final sent = <(String, String)>[];
      final results = <ShareResult>[];
      await pump(tester, sent: sent, results: results);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('trip-card-share')));
        for (var i = 0; i < 40 && sent.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pump();
      expect(sent, hasLength(1));
      expect(sent.single.$1, endsWith('roavvy-trip-story.png'));
      expect(sent.single.$2, contains('Italy'));
      expect(results.single.status, ShareResultStatus.success);
    });

    testWidgets('no photos to pick: no picker, still shareable', (
      tester,
    ) async {
      await pump(tester, sent: [], results: [], ids: const []);
      expect(find.byKey(const Key('trip-card-photo-picker')), findsNothing);
      expect(find.byKey(const Key('trip-card-share')), findsOneWidget);
    });
  });
}
