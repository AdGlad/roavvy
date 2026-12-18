import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/globe_overlay.dart';
import '../../core/ux_v3_flags.dart';
import '../journey/journey_reveal.dart';
import '../journey/quokka_guide.dart';
import '../scan/scan_session.dart';
import '../studio_v2_commerce/signature_tees/wear_it.dart'
    show wearItClockProvider;
import '../studio_v2_commerce/signature_tees/wear_it_pending.dart'
    show wearItPendingStoreProvider;
import 'commerce_entry.dart';

/// How long after an open the pending offer waits, so it never lands on top
/// of the app's first frame or a launch notification's navigation.
const Duration kWearItNextOpenDelay = Duration(seconds: 3);

/// Whether this process has had its cold-start check: a shell rebuilt later
/// in the same session (e.g. after sign-in) is not a new app open.
bool _coldStartChecked = false;

/// Tests: start a fresh "process".
@visibleForTesting
void debugResetWearItNextOpen() => _coldStartChecked = false;

/// M367 (`ux_v3_structure`): shows a scan's pending "Wear it" offer on the
/// next app open (cold start, or a resume after `kWearItNextOpenAway`), at
/// most once. Mounted once by the shell; draws nothing.
///
/// Never interrupts: when a scan, the globe, a Journey reveal or a
/// celebration is running, or anything is pushed over the shell, it leaves
/// the offer pending for the next open.
class WearItNextOpen extends ConsumerStatefulWidget {
  const WearItNextOpen({super.key});

  @override
  ConsumerState<WearItNextOpen> createState() => _WearItNextOpenState();
}

class _WearItNextOpenState extends ConsumerState<WearItNextOpen> {
  late final AppLifecycleListener _lifecycle;
  DateTime? _backgroundedAt;
  Timer? _timer;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _onHide, onResume: _onResume);
    if (!_coldStartChecked) {
      _coldStartChecked = true;
      unawaited(_schedule(coldStart: true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  DateTime _now() => ref.read(wearItClockProvider)();

  void _onHide() => _backgroundedAt ??= _now();

  void _onResume() {
    final away = _backgroundedAt;
    _backgroundedAt = null;
    if (away == null) return;
    unawaited(_schedule(coldStart: false, backgroundedAt: away));
  }

  Future<void> _schedule({
    required bool coldStart,
    DateTime? backgroundedAt,
  }) async {
    if (!ref.read(uxV3FlagsProvider).structure) return;
    // Nothing pending (the usual case): no timer at all.
    try {
      if (await ref.read(wearItPendingStoreProvider).read() == null) return;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _timer?.cancel();
    _timer = Timer(
      kWearItNextOpenDelay,
      () => unawaited(_check(coldStart, backgroundedAt)),
    );
  }

  bool get _busy {
    if (ModalRoute.of(context)?.isCurrent == false) return true;
    if (ref.read(scanSessionProvider).active) return true;
    if (ref.read(globeOverlayProvider).isActive) return true;
    if (ref.read(journeyRevealProvider) != null) return true;
    if (ref.read(quokkaCelebratingProvider)) return true;
    return false;
  }

  Future<void> _check(bool coldStart, DateTime? backgroundedAt) async {
    if (!mounted || _showing || _busy) return;
    _showing = true;
    try {
      await CommerceEntry.maybeShowPendingWearIt(
        context,
        coldStart: coldStart,
        backgroundedAt: backgroundedAt,
      );
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
