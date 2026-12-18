import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  const full = QuestEligibility(
    visitedCountries: 12,
    tripsWithPhotos: 8,
    undatedCountries: 2,
  );

  List<String> days(int n) => [
        for (var i = 1; i <= n; i++)
          '2026-${(1 + (i - 1) ~/ 28).toString().padLeft(2, '0')}-'
              '${(1 + (i - 1) % 28).toString().padLeft(2, '0')}',
      ];

  group('QuestEngine.select', () {
    test('is deterministic for the same date and eligibility', () {
      for (final d in days(60)) {
        expect(
          QuestEngine.select(date: d, eligibility: full),
          QuestEngine.select(date: d, eligibility: full),
        );
      }
    });

    test('offers 3 distinct quests with at least 2 travel quests', () {
      for (final d in days(120)) {
        final q = QuestEngine.select(date: d, eligibility: full);
        expect(q, hasLength(3));
        expect(q.toSet(), hasLength(3));
        expect(q.where((k) => k.travel).length, greaterThanOrEqualTo(2));
      }
    });

    test('varies across days', () {
      final sets = {
        for (final d in days(30))
          QuestEngine.select(date: d, eligibility: full).join(','),
      };
      expect(sets.length, greaterThan(3));
    });

    test('never offers memories without photo trips', () {
      const e = QuestEligibility(visitedCountries: 5, undatedCountries: 1);
      for (final d in days(120)) {
        final q = QuestEngine.select(date: d, eligibility: e);
        expect(q, isNot(contains(QuestKind.openMemory)));
        expect(q.where((k) => k.travel).length, greaterThanOrEqualTo(2));
      }
    });

    test('never offers add dates when every country has a trip', () {
      const e = QuestEligibility(visitedCountries: 5, tripsWithPhotos: 3);
      for (final d in days(120)) {
        expect(
          QuestEngine.select(date: d, eligibility: e),
          isNot(contains(QuestKind.addTripDates)),
        );
      }
    });

    test('scan is only offered to someone with an empty map', () {
      for (final d in days(60)) {
        expect(
          QuestEngine.select(date: d, eligibility: full),
          isNot(contains(QuestKind.scanPhotos)),
        );
      }
      final empty = QuestEngine.select(
        date: '2026-12-19',
        eligibility: const QuestEligibility(),
      );
      expect(
          empty,
          unorderedEquals([
            QuestKind.heritageChallenge,
            QuestKind.worldLeapRun,
            QuestKind.scanPhotos,
          ]));
    });

    test('returns catalogue order', () {
      final q = QuestEngine.select(date: '2026-12-19', eligibility: full);
      final sorted = [...q]..sort((a, b) => a.index.compareTo(b.index));
      expect(q, sorted);
    });
  });

  group('completion', () {
    const quests = [
      QuestKind.heritageChallenge,
      QuestKind.openMemory,
      QuestKind.shareCard,
    ];

    test('events complete their quests only', () {
      expect(
        QuestEngine.completed(quests, [
          QuestEvent.memoryOpened,
          QuestEvent.worldLeapRun,
        ]),
        {QuestKind.openMemory},
      );
      expect(QuestEngine.allDone(quests, [QuestEvent.memoryOpened]), isFalse);
    });

    test('all done when every quest event was seen', () {
      expect(
        QuestEngine.allDone(quests, [
          QuestEvent.shareCompleted,
          QuestEvent.challengePlayed,
          QuestEvent.memoryOpened,
          QuestEvent.memoryOpened,
        ]),
        isTrue,
      );
      expect(QuestEngine.allDone(const [], QuestEvent.values), isFalse);
    });
  });

  group('monthly badge', () {
    test('counts distinct quest days in the month', () {
      final d = [
        '2026-12-01',
        '2026-12-01',
        '2026-12-02',
        '2026-11-30',
        '2025-12-03',
      ];
      expect(QuestEngine.questDaysInMonth(d, 2026, 12), 2);
      expect(QuestEngine.monthKey(2026, 3), '2026-03');
    });

    test('due once at 10 quest days', () {
      expect(
        QuestEngine.monthlyBadgeDue(questDays: 9, alreadyAwarded: false),
        isFalse,
      );
      expect(
        QuestEngine.monthlyBadgeDue(questDays: 10, alreadyAwarded: false),
        isTrue,
      );
      expect(
        QuestEngine.monthlyBadgeDue(questDays: 14, alreadyAwarded: true),
        isFalse,
      );
    });

    test('badge id, title and engine unlocks', () {
      final b = questMonthBadge(2026, 12);
      expect(b.id, 'surprise_quest_month_2026_12');
      expect(b.title, 'December Quester');
      expect(b.hidden, isTrue);
      final at = DateTime(2026, 12, 20);
      final unlocks = SurpriseBadgeEngine.questMonthUnlocks({
        '2026-12': at,
        'bad': at,
      });
      expect(unlocks.keys, ['surprise_quest_month_2026_12']);
      expect(unlocks.values.single.unlockedAt, at);
      expect(
        SurpriseBadgeIds.monthOfQuestMonth('surprise_quest_month_2026_12'),
        (year: 2026, month: 12),
      );
      expect(
          SurpriseBadgeIds.monthOfQuestMonth('surprise_island_hopper'), isNull);
    });
  });
}
