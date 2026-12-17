import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';
import '../map/thumbnail_lru_cache.dart';
import '../shared/thumbnail_channel.dart';

/// The most photos the trip memory sheet shows (M333).
const int kTripPhotoLimit = 30;

/// Up to [limit] of [ids], spread evenly from first to last so a long trip's
/// strip covers the whole trip rather than its first day.
List<String> sampleTripPhotos(List<String> ids, {int limit = kTripPhotoLimit}) {
  if (limit <= 0) return const [];
  if (ids.length <= limit) return List.unmodifiable(ids);
  if (limit == 1) return [ids.first];
  final step = (ids.length - 1) / (limit - 1);
  return List.unmodifiable([
    for (var i = 0; i < limit; i++) ids[(i * step).round()],
  ]);
}

/// Whether the photo library can be read, checked without ever prompting
/// (the scan flow owns the permission prompt). Unknown counts as yes: every
/// thumbnail load still fails safely on its own.
Future<bool> _canReadPhotos() async {
  try {
    final state = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(),
    );
    return state.hasAccess;
  } catch (_) {
    return true;
  }
}

/// The PhotoKit / MediaStore asset ids for [TripRecord]'s photos (M333),
/// oldest first, at most [kTripPhotoLimit].
///
/// Reuses the asset ids the scan already stored (`photo_date_records`), so
/// no new native bridge call is needed. Empty when photo access is denied or
/// the trip has no stored photos (manual trips); the sheet then shows the
/// flag hero. Only ids are read here; pixels load per tile and never leave
/// the device.
final tripPhotoIdsProvider = FutureProvider.autoDispose
    .family<List<String>, TripRecord>((ref, trip) async {
      if (!await _canReadPhotos()) return const [];
      try {
        final records = await ref
            .read(visitRepositoryProvider)
            .loadPhotoRecordsByDateRange(
              trip.countryCode,
              trip.startedOn,
              trip.endedOn,
            );
        final sorted = [...records]
          ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
        final ids = <String>[
          for (final r in sorted)
            if (r.assetId != null && r.assetId!.isNotEmpty) r.assetId!,
        ];
        return sampleTripPhotos(ids);
      } catch (_) {
        return const [];
      }
    });

/// Distinct regions (admin-1 areas) the trip's photos were taken in — the
/// "places" stat. 0 when unknown; the sheet then leaves the stat out.
final tripPlaceCountProvider = FutureProvider.autoDispose
    .family<int, TripRecord>((ref, trip) async {
      try {
        final codes = await ref
            .read(regionRepositoryProvider)
            .loadRegionCodesForTrip(trip);
        return codes.toSet().length;
      } catch (_) {
        return 0;
      }
    });

/// One downscaled photo thumbnail, loaded on demand through the
/// `roavvy/thumbnail` channel and kept in the in-memory LRU cache. Bytes are
/// never written to disk or uploaded (ADR-135).
class TripPhotoThumb extends StatefulWidget {
  const TripPhotoThumb({
    super.key,
    required this.assetId,
    this.size = 600,
    this.fit = BoxFit.cover,
  });

  final String assetId;

  /// Longest side in physical pixels.
  final int size;
  final BoxFit fit;

  @override
  State<TripPhotoThumb> createState() => _TripPhotoThumbState();
}

class _TripPhotoThumbState extends State<TripPhotoThumb> {
  Uint8List? _bytes;

  String get _cacheKey => '${widget.assetId}@${widget.size}';

  @override
  void initState() {
    super.initState();
    _bytes = ThumbnailLruCache.instance.get(_cacheKey);
    if (_bytes == null) _load();
  }

  Future<void> _load() async {
    final bytes = await const ThumbnailChannel().getThumbnail(
      widget.assetId,
      size: widget.size,
    );
    if (bytes == null) return;
    ThumbnailLruCache.instance.put(_cacheKey, bytes);
    if (mounted) setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bytes = _bytes;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child:
          bytes == null
              ? ColoredBox(
                key: const ValueKey('empty'),
                color: cs.surfaceContainerHighest,
                child: const SizedBox.expand(),
              )
              : Image.memory(
                bytes,
                key: const ValueKey('photo'),
                fit: widget.fit,
                width: double.infinity,
                height: double.infinity,
                gaplessPlayback: true,
              ),
    );
  }
}
