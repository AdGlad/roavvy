// M355 B5: no achievement notifications while the app is in the foreground;
// one grouped notification with its own id when it is in the background.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/scan/achievement_notification.dart';
import 'package:shared_models/shared_models.dart';

void main() {
  final posted = <({String title, String body, int id})>[];
  Future<void> fakePost({
    required String title,
    required String body,
    required int id,
  }) async => posted.add((title: title, body: body, id: id));

  setUp(posted.clear);

  final ids = [kAchievements[0].id, kAchievements[1].id, kAchievements[2].id];

  test('foreground: no notification', () async {
    final sent = await notifyUnlockedAchievements(
      ids,
      lifecycle: AppLifecycleState.resumed,
      post: fakePost,
    );
    expect(sent, isFalse);
    expect(posted, isEmpty);
  });

  test('background: exactly one grouped notification for all', () async {
    final sent = await notifyUnlockedAchievements(
      ids,
      lifecycle: AppLifecycleState.paused,
      post: fakePost,
      now: DateTime(2026, 12, 18, 10),
    );
    expect(sent, isTrue);
    expect(posted, hasLength(1));
    expect(posted.single.title, '3 achievements unlocked');
    for (final id in ids) {
      final a = kAchievements.firstWhere((x) => x.id == id);
      expect(posted.single.body, contains(a.title));
    }
  });

  test('a single achievement uses its own title and description', () {
    final a = kAchievements.first;
    final c = groupedAchievementNotification([a.id])!;
    expect(c.title, a.title);
    expect(c.body, a.description);
  });

  test('more than three are summarised', () {
    final many = [for (final a in kAchievements.take(5)) a.id];
    expect(groupedAchievementNotification(many)!.body, endsWith('and 2 more.'));
  });

  test('unknown ids only: nothing to post', () async {
    final sent = await notifyUnlockedAchievements(
      ['nope'],
      lifecycle: AppLifecycleState.paused,
      post: fakePost,
    );
    expect(sent, isFalse);
    expect(posted, isEmpty);
  });

  test('ids differ between scans and avoid the fixed slots', () {
    final a = achievementNotificationId(DateTime(2026, 12, 18, 10, 0, 0));
    final b = achievementNotificationId(DateTime(2026, 12, 18, 10, 0, 7));
    expect(a, isNot(b));
    expect(a, greaterThanOrEqualTo(kAchievementNotificationIdBase));
    expect(a, lessThan(kAchievementNotificationIdBase + 1000));
  });
}
