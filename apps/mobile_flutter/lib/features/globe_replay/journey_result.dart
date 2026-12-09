import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/providers.dart';
import '../cards/card_image_renderer.dart';
import '../commerce_entry/commerce_entry.dart';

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
  const ScanProgressPanel({super.key, required this.onCancel});

  final VoidCallback onCancel;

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
          child: TextButton(
            key: const Key('scan-progress-cancel'),
            onPressed: onCancel,
            child: const Text('Stop scanning'),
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
  });

  final JourneyResult result;
  final VoidCallback onDismiss;

  /// Opens the scan's achievements and celebrations (the summary screen).
  final VoidCallback? onHighlights;

  /// [JourneyResultKind.failed]: scan again.
  final VoidCallback? onRetry;

  /// Limited access: open Settings to allow every photo.
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final shirtOn = ref.watch(commerceEnabledProvider);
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
                  () => showTravelCardPreview(context, result.totalCodes),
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

// ── Share: a ready-made travel card ──────────────────────────────────────────

/// Shows the travel card for [codes] (the flag grid, portrait, which reads
/// well on a phone) and shares it through the native share sheet.
Future<void> showTravelCardPreview(BuildContext context, List<String> codes) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _TravelCardPreviewSheet(codes: codes),
  );
}

class _TravelCardPreviewSheet extends ConsumerStatefulWidget {
  const _TravelCardPreviewSheet({required this.codes});

  final List<String> codes;

  @override
  ConsumerState<_TravelCardPreviewSheet> createState() =>
      _TravelCardPreviewSheetState();
}

class _TravelCardPreviewSheetState
    extends ConsumerState<_TravelCardPreviewSheet> {
  Future<CardRenderResult>? _card;
  bool _sharing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _card ??= CardImageRenderer.render(
      context,
      CardTemplateType.grid,
      codes: widget.codes,
      trips: ref.read(tripListProvider).valueOrNull ?? const <TripRecord>[],
      cardAspectRatio: 4 / 5,
      pixelRatio: 2.5,
    );
  }

  Future<void> _share(CardRenderResult card) async {
    setState(() => _sharing = true);
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/roavvy_travel_map.png');
      await file.writeAsBytes(card.bytes);
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'My Roavvy travel map',
        sharePositionOrigin: origin,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: FutureBuilder<CardRenderResult>(
          future: _card,
          builder: (context, snap) {
            final card = snap.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                  ),
                  child: AspectRatio(
                    aspectRatio: 4 / 5,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child:
                          card != null
                              ? Image.memory(
                                card.bytes,
                                key: const Key('travel-card-preview'),
                                fit: BoxFit.contain,
                              )
                              : snap.hasError
                              ? const Center(
                                child: Text("Couldn't draw your card."),
                              )
                              : const Center(
                                child: CircularProgressIndicator(),
                              ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('travel-card-share'),
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Share'),
                    onPressed:
                        card == null || _sharing ? null : () => _share(card),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
