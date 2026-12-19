// M361 — game image share cards: both games render at 1080×1920 and
// 1080×1080; the sheet shares the image or the text and completes the share
// quest.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/play/daily_quests.dart';
import 'package:mobile_flutter/features/play/game_share_card.dart';
import 'package:mobile_flutter/features/play/game_share_sheet.dart';

class FakeQuestTracker implements QuestTracker {
  final events = <QuestEvent>[];

  @override
  Future<void> record(QuestEvent event) async => events.add(event);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const heritage = HeritageCardData(
  challengeNumber: 202,
  dateLabel: '19 December 2026',
  solved: true,
  cluesUsed: 3,
  guessColors: [Color(0xFF1976D2), Color(0xFFFF6F00)],
  streakDays: 6,
);

const missed = HeritageCardData(
  challengeNumber: 203,
  dateLabel: '20 December 2026',
  solved: false,
  cluesUsed: 5,
  guessColors: [
    Color(0xFF1976D2),
    Color(0xFF1976D2),
    Color(0xFFFF6F00),
    Color(0xFFD32F2F),
    Color(0xFFF9A825),
  ],
);

const leap = WorldLeapCardData(
  dateLabel: '19 December 2026',
  headline: 'Splash! 7 hops, your best this week',
  hops: 7,
  score: 1240,
  route: [
    (-25.3, 133.8),
    (-41.0, 174.0),
    (-17.7, 178.0),
    (13.4, 144.8),
    (35.7, 139.7),
  ],
  weekBest: 1240,
  isWeekBest: true,
);

Future<void> expectRendersAt(
  WidgetTester tester,
  GameCardPainter painter,
  GameCardFormat format,
) async {
  final png = await tester.runAsync(
    () => GameCardRenderer.renderPng(painter, format),
  );
  expect(png, isNotNull);
  final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
  final frame = await tester.runAsync(() => codec!.getNextFrame());
  expect(frame!.image.width, format.width);
  expect(frame.image.height, format.height);
  final out = Platform.environment['SHARE_CARD_OUT'];
  if (out != null) {
    File('$out/${painter.id}_${format.name}.png').writeAsBytesSync(png!);
  }
}

void main() {
  test('formats are 1080×1920 and 1080×1080', () {
    expect(
      (GameCardFormat.story.width, GameCardFormat.story.height),
      (1080, 1920),
    );
    expect(
      (GameCardFormat.square.width, GameCardFormat.square.height),
      (1080, 1080),
    );
  });

  for (final format in GameCardFormat.values) {
    testWidgets('Heritage card renders at ${format.name}', (tester) async {
      await expectRendersAt(
        tester,
        const HeritageCardPainter(heritage),
        format,
      );
      await expectRendersAt(tester, const HeritageCardPainter(missed), format);
    });

    testWidgets('World Leap card renders at ${format.name}', (tester) async {
      await expectRendersAt(tester, const WorldLeapCardPainter(leap), format);
      await expectRendersAt(
        tester,
        const WorldLeapCardPainter(
          WorldLeapCardData(
            dateLabel: '19 December 2026',
            headline: 'Splash! 0 hops',
            hops: 0,
            score: 0,
            route: [],
          ),
        ),
        format,
      );
    });
  }

  test('Heritage headline', () {
    expect(heritage.headline, 'Solved with 3 clues');
    expect(missed.headline, 'Played today');
  });

  test('M371 H4: Heritage card is spoiler-free (number, grid, streak)', () {
    expect(heritage.cardTexts, [
      'ROAVVY · HERITAGE DAILY #202',
      '19 December 2026',
      'Solved with 3 clues',
      '6-day streak',
    ]);
    // No streak, no pill.
    expect(missed.streakLabel, isNull);
    expect(missed.cardTexts, hasLength(3));
  });

  group('GameShareSheet', () {
    late FakeQuestTracker tracker;
    late Directory tmp;

    setUp(() {
      tracker = FakeQuestTracker();
      tmp = Directory.systemTemp.createTempSync('m361');
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    Widget sheet({
      required GameImageSender image,
      required GameTextSender text,
    }) => ProviderScope(
      overrides: [
        uxV3FlagsProvider.overrideWithValue(const UxV3Flags(habit: true)),
        questTrackerProvider.overrideWithValue(tracker),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: GameShareSheet(
            painter: const HeritageCardPainter(heritage),
            text: 'Roavvy Daily #202',
            title: 'Share your Heritage day',
            sendImage: image,
            sendText: text,
            tempDir: () async => tmp,
          ),
        ),
      ),
    );

    testWidgets('offers both sizes and shares the image', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? sentPath;
      String? sentText;
      await tester.pumpWidget(
        sheet(
          image: (path, text, _) async {
            sentPath = path;
            sentText = text;
          },
          text: (_, __) async {},
        ),
      );
      expect(find.byKey(const Key('game-share-preview-story')), findsOneWidget);
      await tester.tap(find.text('Square 1:1'));
      await tester.pump();
      expect(
        find.byKey(const Key('game-share-preview-square')),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('game-share-image')));
        for (var i = 0; i < 50 && sentPath == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pump();
      expect(sentPath, endsWith('roavvy-heritage-square.png'));
      expect(File(sentPath!).existsSync(), isTrue);
      expect(sentText, 'Roavvy Daily #202');
      expect(tracker.events, [QuestEvent.shareCompleted]);
    });

    testWidgets('keeps the text share for messages', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? sent;
      await tester.pumpWidget(
        sheet(
          image: (_, __, ___) async {},
          text: (text, _) async => sent = text,
        ),
      );
      await tester.tap(find.byKey(const Key('game-share-text')));
      await tester.pump();
      expect(sent, 'Roavvy Daily #202');
      expect(tracker.events, [QuestEvent.shareCompleted]);
    });
  });
}
