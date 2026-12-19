import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/heritage_flags.dart';
import '../../core/notification_service.dart';
import '../challenge/heritage_naming.dart';
import '../notifications/notification_kind.dart';
import '../notifications/notification_prefs.dart';

/// Notifications settings (M366, ADR-199): one switch per type with an
/// example line, quiet hours and "Send a test". Reached from Privacy &
/// account for now; M365 moves it into You.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key, this.onSendTest});

  /// Sends the test notification; defaults to [NotificationService.sendTest].
  final Future<void> Function()? onSendTest;

  static const _rows = <(NotificationKind, String, String)>[
    (NotificationKind.memory, 'Memories', 'Two years ago today: Kyoto'),
    (
      NotificationKind.challenge,
      'Daily Challenge',
      "Today's site: 5 clues, 2 minutes",
    ),
    (NotificationKind.recap, 'Year in Travel', 'Your 2026 in Travel… so far'),
    (
      NotificationKind.scanNudge,
      'New trips to scan',
      'Back from anywhere since Japan in October?',
    ),
    (NotificationKind.achievement, 'Badges', 'New badge: Five continents'),
    (NotificationKind.orderUpdate, 'Order updates', 'Your tee has shipped'),
  ];

  Future<void> _save(WidgetRef ref, NotificationPrefs prefs) async {
    await ref.read(notificationPrefsProvider.notifier).set(prefs);
    // Re-plan what is scheduled (turning a type back on restores it).
    unawaited(NotificationService.instance.policy?.reconcile());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefsAsync = ref.watch(notificationPrefsProvider);
    final commerce = ref.watch(commerceEnabledProvider);
    // M374: one name, "Heritage Daily" (heritage_v2).
    final heritageV2 = ref.watch(heritageV2Provider);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: prefsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load settings')),
        data:
            (prefs) => ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    'At most one notification a day, never while Roavvy is open.',
                  ),
                ),
                for (final (kind, title, example) in _rows)
                  if (kind != NotificationKind.orderUpdate || commerce)
                    SwitchListTile(
                      key: Key('notif-${kind.name}'),
                      title: Text(
                        kind == NotificationKind.challenge
                            ? heritageGameName(v2: heritageV2)
                            : title,
                      ),
                      subtitle: Text('“$example”'),
                      value: prefs.allows(kind),
                      onChanged: (v) => _save(ref, prefs.withKind(kind, v)),
                    ),
                const Divider(),
                SwitchListTile(
                  key: const Key('notif-quiet'),
                  title: const Text('Quiet hours'),
                  subtitle: Text(
                    'Nothing between ${_fmt(prefs.quietStartMinutes)} and '
                    '${_fmt(prefs.quietEndMinutes)}',
                  ),
                  value: prefs.quietHoursOn,
                  onChanged: (v) => _save(ref, prefs.copyWith(quietHoursOn: v)),
                ),
                if (prefs.quietHoursOn) ...[
                  _timeTile(
                    context,
                    key: const Key('notif-quiet-start'),
                    label: 'From',
                    minutes: prefs.quietStartMinutes,
                    onPicked:
                        (m) => _save(ref, prefs.copyWith(quietStartMinutes: m)),
                  ),
                  _timeTile(
                    context,
                    key: const Key('notif-quiet-end'),
                    label: 'Until',
                    minutes: prefs.quietEndMinutes,
                    onPicked:
                        (m) => _save(ref, prefs.copyWith(quietEndMinutes: m)),
                  ),
                ],
                const Divider(),
                ListTile(
                  key: const Key('notif-send-test'),
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Send a test'),
                  subtitle: const Text('Arrives in a few seconds'),
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final enabled =
                        onSendTest == null
                            ? await NotificationService.instance
                                .notificationsEnabled()
                            : true;
                    if (enabled == false) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Notifications are off for Roavvy in your phone’s '
                            'Settings.',
                          ),
                        ),
                      );
                      return;
                    }
                    await (onSendTest ??
                        NotificationService.instance.sendTest)();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Test sent. Watch for it.')),
                    );
                  },
                ),
              ],
            ),
      ),
    );
  }

  Widget _timeTile(
    BuildContext context, {
    required Key key,
    required String label,
    required int minutes,
    required ValueChanged<int> onPicked,
  }) => ListTile(
    key: key,
    contentPadding: const EdgeInsets.only(left: 32, right: 16),
    title: Text(label),
    trailing: Text(_fmt(minutes)),
    onTap: () async {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      );
      if (picked != null) onPicked(picked.hour * 60 + picked.minute);
    },
  );

  static String _fmt(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}
