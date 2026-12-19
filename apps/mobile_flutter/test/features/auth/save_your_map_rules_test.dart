import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/auth/save_your_map_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const fresh = SaveYourMapPromptState();

  group('SaveYourMapPromptRules', () {
    test('shows on the first result for an anonymous user', () {
      expect(
        SaveYourMapPromptRules.shouldShow(
          fresh,
          countryCount: 5,
          isAnonymous: true,
        ),
        isTrue,
      );
    });

    test('never for a linked user or an empty map', () {
      expect(
        SaveYourMapPromptRules.shouldShow(
          fresh,
          countryCount: 5,
          isAnonymous: false,
        ),
        isFalse,
      );
      expect(
        SaveYourMapPromptRules.shouldShow(
          fresh,
          countryCount: 0,
          isAnonymous: true,
        ),
        isFalse,
      );
    });

    test('after showing, waits for the next new country', () {
      final s = SaveYourMapPromptRules.recordShown(fresh, 5);
      expect(
        s,
        const SaveYourMapPromptState(timesShown: 1, lastShownAtCount: 5),
      );
      expect(
        SaveYourMapPromptRules.shouldShow(
          s,
          countryCount: 5,
          isAnonymous: true,
        ),
        isFalse,
      );
      expect(
        SaveYourMapPromptRules.shouldShow(
          s,
          countryCount: 6,
          isAnonymous: true,
        ),
        isTrue,
      );
    });

    test('at most 3 times', () {
      var s = fresh;
      var shows = 0;
      for (var count = 1; count <= 10; count++) {
        if (SaveYourMapPromptRules.shouldShow(
          s,
          countryCount: count,
          isAnonymous: true,
        )) {
          s = SaveYourMapPromptRules.recordShown(s, count);
          shows++;
        }
      }
      expect(shows, SaveYourMapPromptRules.maxShows);
      expect(s.timesShown, 3);
    });
  });

  group('SaveYourMapPromptStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('claimShowing persists and applies the rules', () async {
      const store = SaveYourMapPromptStore();
      expect(
        await store.claimShowing(countryCount: 3, isAnonymous: true),
        isTrue,
      );
      // Same map again (e.g. an unchanged scan): no.
      expect(
        await store.claimShowing(countryCount: 3, isAnonymous: true),
        isFalse,
      );
      expect(
        await store.claimShowing(countryCount: 4, isAnonymous: true),
        isTrue,
      );
      expect(
        await store.claimShowing(countryCount: 5, isAnonymous: true),
        isTrue,
      );
      // Fourth new country: limit reached.
      expect(
        await store.claimShowing(countryCount: 6, isAnonymous: true),
        isFalse,
      );
      expect(
        await store.load(),
        const SaveYourMapPromptState(timesShown: 3, lastShownAtCount: 5),
      );
    });

    test('linked users never claim a showing', () async {
      const store = SaveYourMapPromptStore();
      expect(
        await store.claimShowing(countryCount: 3, isAnonymous: false),
        isFalse,
      );
      expect(await store.load(), const SaveYourMapPromptState());
    });
  });
}
