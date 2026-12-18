import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../celebration/celebration_mode.dart';
import '../globe_replay/journey_result.dart';

// M358 / ADR-199 (`ux_v3_first_run`): a scan you can leave.
//
// The running scan belongs to the shell, not to a modal route: MainShell asks
// [ScanSessionNotifier] to start one and hosts the scan runner (ScanScreen in
// hosted mode) in its own body stack, outside the tab IndexedStack, so tab
// switches never dispose it. The first reveal plays full screen, then the
// session collapses to a [ScanPill] above the tab bar; tapping the pill
// reopens the full view.

/// The first reveal ends when this many new countries have been found...
const kRevealCountries = 3;

/// ...or after this long, whichever comes first.
const kRevealMaxDuration = Duration(seconds: 10);

/// The reveal always shows at least this long, so three countries found in
/// the very first batch still get a moment on the globe.
const kRevealMinDuration = Duration(seconds: 3);

/// Whether the full-screen first reveal should collapse to the pill.
bool shouldCollapseReveal({
  required int countriesFound,
  required Duration elapsed,
}) {
  if (elapsed >= kRevealMaxDuration) return true;
  return countriesFound >= kRevealCountries && elapsed >= kRevealMinDuration;
}

/// One running scan, as the shell sees it.
@immutable
class ScanSessionState {
  const ScanSessionState({
    this.id = 0,
    this.active = false,
    this.forceFullScan = false,
    this.collapsed = false,
    this.resultReady = false,
  });

  /// Increments per scan; keys the hosted runner so a new scan is a new one.
  final int id;
  final bool active;
  final bool forceFullScan;

  /// The full view is closed and the pill shows instead.
  final bool collapsed;

  /// The scan has finished and its result panel is waiting.
  final bool resultReady;

  ScanSessionState copyWith({bool? collapsed, bool? resultReady}) =>
      ScanSessionState(
        id: id,
        active: active,
        forceFullScan: forceFullScan,
        collapsed: collapsed ?? this.collapsed,
        resultReady: resultReady ?? this.resultReady,
      );
}

/// Owns the scan's lifetime for the shell. At most one scan runs: [start]
/// while one is active does nothing, so a resume, a second tap on Scan or a
/// notification can never start a second scan (or award its XP twice).
class ScanSessionNotifier extends StateNotifier<ScanSessionState> {
  ScanSessionNotifier({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(const ScanSessionState());

  final DateTime Function() _clock;

  // Active scan time, paused while the app is in the background so the
  // estimate isn't skewed by time iOS had the scan suspended.
  Duration _banked = Duration.zero;
  DateTime? _runningSince;

  /// Starts a scan. False (and nothing changes) when one is already running.
  bool start({bool forceFullScan = false}) {
    if (state.active) return false;
    _banked = Duration.zero;
    _runningSince = _clock();
    state = ScanSessionState(
      id: state.id + 1,
      active: true,
      forceFullScan: forceFullScan,
    );
    return true;
  }

  void collapse() {
    if (state.active && !state.collapsed) {
      state = state.copyWith(collapsed: true);
    }
  }

  void expand() {
    if (state.active && state.collapsed) {
      state = state.copyWith(collapsed: false);
    }
  }

  /// The scan finished; its result is ready to show.
  void markResultReady() {
    if (state.active && !state.resultReady) {
      _pauseClock();
      state = state.copyWith(resultReady: true);
    }
  }

  /// The scan and its result are done with; the runner goes away.
  void end() {
    if (!state.active) return;
    _pauseClock();
    state = ScanSessionState(id: state.id);
  }

  /// The app went to the background.
  void pause() => _pauseClock();

  /// The app came back.
  void resume() {
    if (state.active && !state.resultReady) _runningSince ??= _clock();
  }

  void _pauseClock() {
    final since = _runningSince;
    if (since != null) _banked += _clock().difference(since);
    _runningSince = null;
  }

  /// Foreground time the current scan has been running.
  Duration get elapsed {
    final since = _runningSince;
    return since == null ? _banked : _banked + _clock().difference(since);
  }
}

final scanSessionProvider =
    StateNotifierProvider<ScanSessionNotifier, ScanSessionState>(
      (_) => ScanSessionNotifier(),
    );

// ── Progress text ─────────────────────────────────────────────────────────────

/// Fraction of the library processed, or null without an estimate.
double? scanFraction(ScanProgressSnapshot s) {
  final total = s.estimatedTotal;
  if (total == null || total <= 0) return null;
  return (s.processed / total).clamp(0.0, 0.99);
}

/// Time left from the rate so far, or null while too early to say.
Duration? scanTimeLeft(ScanProgressSnapshot s, Duration elapsed) {
  final f = scanFraction(s);
  if (f == null || f < 0.02 || elapsed < const Duration(seconds: 2)) {
    return null;
  }
  final totalMs = elapsed.inMilliseconds / f;
  return Duration(milliseconds: (totalMs - elapsed.inMilliseconds).round());
}

String _timeLeftLabel(Duration left) {
  if (left < const Duration(seconds: 50)) return 'under a minute';
  final mins = (left.inSeconds / 60).round().clamp(1, 999);
  return 'about $mins min';
}

/// "Scanning · 42% · about 2 min · 9 countries"; parts without data are left
/// out. Once every photo is in: "Finishing · 9 countries".
String scanPillText(ScanProgressSnapshot s, Duration elapsed) {
  final countries =
      '${s.countries} ${s.countries == 1 ? 'country' : 'countries'}';
  if (s.photosDone) return 'Finishing · $countries';
  final parts = <String>['Scanning'];
  final f = scanFraction(s);
  if (f != null) parts.add('${(f * 100).floor()}%');
  final left = scanTimeLeft(s, elapsed);
  if (left != null) parts.add(_timeLeftLabel(left));
  parts.add(countries);
  return parts.join(' · ');
}

/// The pill once the result is waiting.
String scanPillDoneText(ScanProgressSnapshot? s) {
  final n = s?.countries ?? 0;
  return 'Scan done · $n ${n == 1 ? 'country' : 'countries'} · See result';
}

// ── Haptics ───────────────────────────────────────────────────────────────────

/// A light haptic per newly found country, at most one per [interval]
/// (Celebrations Full and Calm: light; Off: none).
class CountryFoundHaptics {
  CountryFoundHaptics({
    Future<void> Function()? impact,
    DateTime Function()? clock,
    this.interval = const Duration(milliseconds: 250),
  }) : _impact = impact ?? HapticFeedback.lightImpact,
       _clock = clock ?? DateTime.now;

  final Future<void> Function() _impact;
  final DateTime Function() _clock;
  final Duration interval;
  DateTime? _last;

  /// [found] new countries just appeared. Returns whether a haptic fired.
  bool countriesFound(int found, CelebrationMode mode) {
    if (found <= 0 || !mode.haptics) return false;
    final now = _clock();
    final last = _last;
    if (last != null && now.difference(last) < interval) return false;
    _last = now;
    _impact().catchError((_) {});
    return true;
  }
}

// ── Pill ──────────────────────────────────────────────────────────────────────

const _kTeal = Color(0xFF0F6E66);
const _kGold = Color(0xFFF5B301);

/// The scan pill above the tab bar. Tap reopens the full view.
class ScanPill extends ConsumerStatefulWidget {
  const ScanPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  ConsumerState<ScanPill> createState() => _ScanPillState();
}

class _ScanPillState extends ConsumerState<ScanPill> {
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(scanProgressProvider);
    final session = ref.watch(scanSessionProvider);
    final done = session.resultReady;
    final elapsed = ref.read(scanSessionProvider.notifier).elapsed;
    final label =
        done
            ? scanPillDoneText(s)
            : scanPillText(s ?? const ScanProgressSnapshot(), elapsed);
    final f = s == null ? null : scanFraction(s);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        key: const Key('scan-pill'),
        color: done ? _kGold : _kTeal,
        elevation: 6,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (done)
                  const Icon(Icons.public, size: 18, color: Colors.black87)
                else
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: f,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    key: const Key('scan-pill-text'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: done ? Colors.black87 : Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
