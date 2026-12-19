import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/ux_v3_flags.dart';
import '../auth/save_your_map.dart';
import '../commerce_entry/commerce_entry.dart';
import '../onboarding/first_result_extras.dart';
import '../share_card/share_card_sheet.dart';

// M254 — the end of a scan or replay on the home globe: what happened, and
// the two things to do next (share the travel map, make a travel shirt).

/// What a scan (or a replay) ended with. Drives the result panel's copy and
/// which actions it offers.
enum JourneyResultKind {
  /// The first successful full scan: the whole count is the news.
  firstScan,

  /// A later scan that found countries the map didn't have.
  newCountries,

  /// A later scan that found nothing new.
  unchanged,

  /// No geotagged photos were found.
  zero,

  /// The scan failed.
  failed,

  /// A historical replay finished (not a scan).
  replay,
}

/// The result shown over the globe when a scan or replay ends.
@immutable
class JourneyResult {
  const JourneyResult({
    required this.kind,
    this.totalCodes = const [],
    this.newCodes = const [],
    this.limitedAccess = false,
    this.stoppedEarly = false,
    this.errorMessage,
  });

  final JourneyResultKind kind;

  /// Every visited country after the scan (or in the replay), ISO alpha-2.
  final List<String> totalCodes;

  /// The countries this scan added.
  final List<String> newCodes;

  /// Photo access is limited to selected photos, so the count may be short.
  final bool limitedAccess;

  /// The traveller stopped the scan before every photo was checked. What
  /// was found is kept; the next scan checks the rest.
  final bool stoppedEarly;

  /// [JourneyResultKind.failed]: what went wrong, in the user's words.
  final String? errorMessage;

  int get total => totalCodes.length;

  static String _countries(int n) => n == 1 ? 'country' : 'countries';

  /// The spotlight line: the actual count, or the change.
  String get headline => switch (kind) {
    JourneyResultKind.firstScan =>
      '$total ${_countries(total)} in your camera roll',
    JourneyResultKind.newCountries =>
      '${newCodes.length} new ${_countries(newCodes.length)} found · $total total',
    JourneyResultKind.unchanged => 'No new countries · $total total',
    JourneyResultKind.zero => 'No travel photos found',
    JourneyResultKind.failed => 'The scan stopped',
    JourneyResultKind.replay => '$total ${_countries(total)} · your journey',
  };

  /// The supporting line under [headline], or null.
  String? get detail {
    if (stoppedEarly && kind != JourneyResultKind.failed) {
      return 'You stopped the scan early. What was found is saved — scan '
          'again to check the rest of your photos.';
    }
    if (limitedAccess) {
      return 'Roavvy can only see the photos you selected, so some trips '
          'may be missing.';
    }
    return switch (kind) {
      JourneyResultKind.firstScan => 'Your travel map is ready.',
      JourneyResultKind.newCountries => null,
      JourneyResultKind.unchanged => 'Your map is up to date.',
      JourneyResultKind.zero =>
        'Roavvy looks for photos with a location. Check that the Camera app '
            'can use Location Services, then scan again.',
      JourneyResultKind.failed =>
        errorMessage ?? 'Something went wrong. Your earlier results are safe.',
      JourneyResultKind.replay => null,
    };
  }

  /// Whether the panel offers sharing and a shirt (there is a map to share).
  bool get hasMap => total > 0 && kind != JourneyResultKind.failed;

  /// An unchanged scan only needs brief feedback: the panel dismisses itself.
  bool get autoDismiss =>
      kind == JourneyResultKind.unchanged && !limitedAccess && !stoppedEarly;

  /// Whether the result may offer "Save your map" (M356): a scan that put
  /// new countries on the map.
  bool get offersSaveYourMap =>
      hasMap &&
      (kind == JourneyResultKind.firstScan ||
          kind == JourneyResultKind.newCountries);

  /// The countries a shirt starts with: the new ones when a scan found
  /// some, otherwise every country.
  List<String> get shirtCodes => newCodes.isNotEmpty ? newCodes : totalCodes;
}

/// Live numbers shown while photos are being processed.
@immutable
class ScanProgressSnapshot {
  const ScanProgressSnapshot({
    this.processed = 0,
    this.estimatedTotal,
    this.countries = 0,
    this.trips = 0,
    this.photosDone = false,
  });

  /// Geotagged photos processed so far.
  final int processed;

  /// The library's estimated photo count, when PhotoKit reports one.
  final int? estimatedTotal;
  final int countries;
  final int trips;

  /// Every photo has been processed (the globe may still be presenting).
  final bool photosDone;

  ScanProgressSnapshot copyWith({
    int? processed,
    int? estimatedTotal,
    int? countries,
    int? trips,
    bool? photosDone,
  }) => ScanProgressSnapshot(
    processed: processed ?? this.processed,
    estimatedTotal: estimatedTotal ?? this.estimatedTotal,
    countries: countries ?? this.countries,
    trips: trips ?? this.trips,
    photosDone: photosDone ?? this.photosDone,
  );

  @override
  bool operator ==(Object other) =>
      other is ScanProgressSnapshot &&
      other.processed == processed &&
      other.estimatedTotal == estimatedTotal &&
      other.countries == countries &&
      other.trips == trips &&
      other.photosDone == photosDone;

  @override
  int get hashCode =>
      Object.hash(processed, estimatedTotal, countries, trips, photosDone);
}

/// The live scan numbers, for the globe's stats strip and the skip panel.
/// Null when no scan is running. Written by the scan (coalesced), read by
/// small widgets only, so a busy scan never rebuilds the whole overlay.
final scanProgressProvider = StateProvider<ScanProgressSnapshot?>(
  (ref) => null,
);

String _thousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// One line of scan stats: "1,240 photos · 12 countries · 9 trips", or, once
/// every photo is in, "All photos checked · 18 countries — finishing your
/// journey".
String scanStatsLine(ScanProgressSnapshot s, {bool presenting = true}) {
  final countries =
      '${s.countries} ${s.countries == 1 ? 'country' : 'countries'}';
  final trips = '${s.trips} ${s.trips == 1 ? 'trip' : 'trips'}';
  if (s.photosDone) {
    return presenting
        ? 'All photos checked · $countries · $trips — finishing your journey'
        : 'All photos checked · $countries · $trips';
  }
  return '${_thousands(s.processed)} photos · $countries · $trips';
}

/// The stats strip over the globe during a scan. Watches only
/// [scanProgressProvider], so it rebuilds on progress, not every frame.
class ScanStatsStrip extends ConsumerWidget {
  const ScanStatsStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(scanProgressProvider);
    if (s == null) return const SizedBox.shrink();
    return Container(
      key: const Key('scan-stats-strip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        scanStatsLine(s),
        style: const TextStyle(color: Colors.white, fontSize: 13),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// The panel shown after the globe presentation is skipped while photos are
/// still being processed. It turns into the result panel when they finish.
class ScanProgressPanel extends ConsumerWidget {
  const ScanProgressPanel({super.key, required this.onCancel, this.onMinimise});

  final VoidCallback onCancel;

  /// M358: back to exploring while the scan runs on (the scan pill).
  final VoidCallback? onMinimise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(scanProgressProvider) ?? const ScanProgressSnapshot();
    final text = Theme.of(context).textTheme;
    return _PanelCard(
      key: const Key('scan-progress-panel'),
      children: [
        Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Still checking your photos…',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(scanStatsLine(s, presenting: false), style: text.bodyMedium),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 4,
            children: [
              TextButton(
                key: const Key('scan-progress-cancel'),
                onPressed: onCancel,
                child: const Text('Stop scanning'),
              ),
              if (onMinimise != null)
                FilledButton(
                  key: const Key('scan-progress-minimise'),
                  onPressed: onMinimise,
                  child: const Text('Keep exploring'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The compact, dismissible result panel over the globe.
class JourneyResultPanel extends ConsumerWidget {
  const JourneyResultPanel({
    super.key,
    required this.result,
    required this.onDismiss,
    this.onHighlights,
    this.onRetry,
    this.onOpenSettings,
    this.onSeeOnJourney,
    this.xpEarned = 0,
  });

  final JourneyResult result;
  final VoidCallback onDismiss;

  /// Opens the scan's achievements and celebrations (the summary screen).
  final VoidCallback? onHighlights;

  /// [JourneyResultKind.failed]: scan again.
  final VoidCallback? onRetry;

  /// Limited access: open Settings to allow every photo.
  final VoidCallback? onOpenSettings;

  /// M358 (`ux_v3_first_run`): the one primary button, which plays the M332
  /// Journey reveal and its celebrations.
  final VoidCallback? onSeeOnJourney;

  /// M358: XP this scan actually awarded.
  final int xpEarned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(uxV3FlagsProvider).firstRun && onSeeOnJourney != null) {
      return _buildV3(context);
    }
    final text = Theme.of(context).textTheme;
    // M367 (`ux_v3_structure`): no tee at the moment of discovery; the next
    // app open offers it instead. A replay keeps it.
    final shirtOn =
        ref.watch(commerceEnabledProvider) &&
        !(ref.watch(uxV3FlagsProvider).structure &&
            result.kind != JourneyResultKind.replay);
    final detail = result.detail;
    return _PanelCard(
      key: const Key('journey-result-panel'),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                result.headline,
                key: const Key('journey-result-headline'),
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const Key('journey-result-close'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: onDismiss,
            ),
          ],
        ),
        // M357: "You guessed 8. You've been to 13!" (ux_v3_first_run, once).
        if (result.offersSaveYourMap)
          FirstGuessLine(countryCount: result.total),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail, style: text.bodyMedium),
        ],
        if (result.hasMap) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('journey-share'),
              icon: const Icon(Icons.ios_share),
              label: const Text('Share my travel map'),
              onPressed:
                  () => showShareCardSheet(
                    context,
                    codes: result.totalCodes,
                    newCodes: result.newCodes,
                  ),
            ),
          ),
          if (shirtOn) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('journey-shirt'),
                icon: const Icon(Icons.checkroom_outlined),
                label: const Text('Make my travel shirt'),
                onPressed:
                    () =>
                        CommerceEntry.previewWearIt(context, result.shirtCodes),
              ),
            ),
          ],
          // M357: the one-time notification ask (ux_v3_first_run).
          if (result.kind != JourneyResultKind.replay)
            const NotificationAskRow(),
          // M356: "Save your map" for anonymous users (ux_v3_first_run;
          // renders nothing otherwise). M358 moves it to the new result.
          if (result.offersSaveYourMap)
            SaveYourMapResultPrompt(countryCount: result.total),
        ],
        if (onHighlights != null ||
            onRetry != null ||
            (result.limitedAccess && onOpenSettings != null))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                if (result.limitedAccess && onOpenSettings != null)
                  TextButton(
                    key: const Key('journey-open-settings'),
                    onPressed: onOpenSettings,
                    child: const Text('Allow all photos'),
                  ),
                if (onRetry != null)
                  TextButton(
                    key: const Key('journey-retry'),
                    onPressed: onRetry,
                    child: const Text('Scan again'),
                  ),
                if (onHighlights != null)
                  TextButton(
                    key: const Key('journey-highlights'),
                    onPressed: onHighlights,
                    child: const Text('See highlights'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// M358: one result, one next step.
extension on JourneyResultPanel {
  Widget _buildV3(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final nothingNew = result.kind == JourneyResultKind.unchanged;
    final detail =
        nothingNew && !result.stoppedEarly && !result.limitedAccess
            ? 'Your map is up to date · ${result.total} '
                '${result.total == 1 ? 'country' : 'countries'}'
            : result.detail;
    final journeyButton = result.hasMap || nothingNew;
    return _PanelCard(
      key: const Key('journey-result-panel'),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                nothingNew ? 'Nothing new this time' : result.headline,
                key: const Key('journey-result-headline'),
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const Key('journey-result-close'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: onDismiss,
            ),
          ],
        ),
        if (result.offersSaveYourMap)
          FirstGuessLine(countryCount: result.total),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail, style: text.bodyMedium),
        ],
        if (xpEarned > 0) ...[
          const SizedBox(height: 6),
          Text(
            '+$xpEarned XP',
            key: const Key('journey-result-xp'),
            style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              // Gold for rewards; a deeper gold on light surfaces for contrast.
              color:
                  Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFFF5B301)
                      : const Color(0xFF8A6500),
            ),
          ),
        ],
        if (journeyButton) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('journey-see-on-journey'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F6E66),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.route),
              label: Text(
                nothingNew ? 'Go to your Journey' : 'See it on your Journey',
              ),
              onPressed: onSeeOnJourney,
            ),
          ),
        ],
        if (result.hasMap && !nothingNew) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('journey-share'),
              icon: const Icon(Icons.ios_share),
              label: const Text('Share my map'),
              onPressed:
                  () => showShareCardSheet(
                    context,
                    codes: result.totalCodes,
                    newCodes: result.newCodes,
                  ),
            ),
          ),
        ],
        // M356: "Save your map" for anonymous users (renders nothing
        // otherwise), then the M357 one-time notification ask.
        if (result.offersSaveYourMap)
          SaveYourMapResultPrompt(countryCount: result.total),
        if (result.hasMap && result.kind != JourneyResultKind.replay)
          const NotificationAskRow(),
        if (onRetry != null || (result.limitedAccess && onOpenSettings != null))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                if (result.limitedAccess && onOpenSettings != null)
                  TextButton(
                    key: const Key('journey-open-settings'),
                    onPressed: onOpenSettings,
                    child: const Text('Allow all photos'),
                  ),
                if (onRetry != null)
                  TextButton(
                    key: const Key('journey-retry'),
                    onPressed: onRetry,
                    child: const Text('Scan again'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PanelCard extends StatelessWidget {
  const _PanelCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Material(
          elevation: 8,
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
