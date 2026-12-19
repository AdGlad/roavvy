import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/data/journey_seen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('first run seeds everything as seen', () async {
    final store = JourneySeenStore();
    final seen = await store.loadSeen(currentIds: {'t1', 't2', 'countries_1'});
    expect(seen, {'t1', 't2', 'countries_1'});
    expect(await store.newSinceLastView({'t1', 't2', 'countries_1'}), isEmpty);
  });

  test('ids added after seeding are new until markViewed', () async {
    final store = JourneySeenStore();
    await store.loadSeen(currentIds: {'t1'});

    expect(await store.newSinceLastView({'t1', 't2', 'countries_3'}), {
      't2',
      'countries_3',
    });

    await store.markViewed({'t2'});
    expect(await store.newSinceLastView({'t1', 't2', 'countries_3'}), {
      'countries_3',
    });

    await store.markViewed({'countries_3'});
    expect(await store.newSinceLastView({'t1', 't2', 'countries_3'}), isEmpty);
  });

  test('seeding happens only once and persists across instances', () async {
    await JourneySeenStore().loadSeen(currentIds: {'t1'});
    // A new instance (next launch) must not re-seed with the new id.
    expect(await JourneySeenStore().newSinceLastView({'t1', 't9'}), {'t9'});
  });

  test('a fresh install with no trips flags the first scan as new', () async {
    final store = JourneySeenStore();
    await store.loadSeen(currentIds: const {});
    expect(await store.newSinceLastView({'t1'}), {'t1'});
  });

  test('markViewed before any load counts as seeded', () async {
    final store = JourneySeenStore();
    await store.markViewed({'t1'});
    expect(await store.newSinceLastView({'t1', 't2'}), {'t2'});
  });
}
