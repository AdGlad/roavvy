import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notification_service.dart';
import '../../core/ux_v3_flags.dart';
import 'badges_providers.dart';

/// Invisible widget in the app shell (M363). With `ux_v3_progress` on it:
/// - opens the Badges screen when an achievement notification is tapped
///   ([NotificationService.pendingBadgeId], M366): one badge opens focused
///   on it, an empty id opens the shelf;
/// - runs [BadgeRewardsSync] on start and whenever the app resumes, so
///   records and surprise badges earned outside a scan get their XP once.
///
/// With the flag off it does nothing (a badge notification still switches to
/// Stats, as before).
class BadgesHost extends ConsumerStatefulWidget {
  const BadgesHost({super.key, this.notifications});

  /// Overridable in tests.
  final NotificationService? notifications;

  @override
  ConsumerState<BadgesHost> createState() => _BadgesHostState();
}

class _BadgesHostState extends ConsumerState<BadgesHost>
    with WidgetsBindingObserver {
  NotificationService get _service =>
      widget.notifications ?? NotificationService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.pendingBadgeId.addListener(_onPendingBadge);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onPendingBadge(); // a cold-start deep link set before we mounted
      unawaited(_sync());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.pendingBadgeId.removeListener(_onPendingBadge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_sync());
  }

  Future<void> _sync() async {
    if (!mounted || !ref.read(uxV3FlagsProvider).progress) return;
    await ref.read(badgeRewardsSyncProvider).run();
    if (mounted) ref.invalidate(badgesModelProvider);
  }

  void _onPendingBadge() {
    final id = _service.pendingBadgeId.value;
    if (id == null || !mounted) return;
    if (!ref.read(uxV3FlagsProvider).progress) return;
    _service.pendingBadgeId.value = null;
    unawaited(openBadges(context, focusId: id.isEmpty ? null : id));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
