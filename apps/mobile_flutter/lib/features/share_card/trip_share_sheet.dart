import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../shared/thumbnail_channel.dart';
import '../travel_timeline/trip_photos.dart' show TripPhotoThumb;
import 'share_card_data.dart';
import 'share_card_renderer.dart';
import 'share_card_style.dart';
import 'trip_card_style.dart';

/// Shares one finished Trip card file and reports the outcome (for the
/// once-per-trip share XP, M330). Swappable in tests.
typedef TripCardSender =
    Future<ShareResult> Function(String path, String text, Rect? origin);

/// Loads one picked photo as pixels for the card. Swappable in tests.
typedef TripPhotoLoader = Future<ui.Image?> Function(String assetId);

Future<ShareResult> _shareTripCard(String path, String text, Rect? origin) =>
    Share.shareXFiles(
      [XFile(path, mimeType: 'image/png')],
      text: text,
      subject: 'My trip, mapped by Roavvy',
      sharePositionOrigin: origin,
    );

/// Loads a photo downscaled to at most 1080 px and decodes it. The bytes stay
/// in memory: only the rendered card (pixels, no EXIF) is ever written out.
Future<ui.Image?> _loadPhoto(String assetId) async {
  final bytes = await const ThumbnailChannel().getThumbnail(
    assetId,
    size: 1080,
  );
  if (bytes == null) return null;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  } catch (_) {
    return null;
  }
}

/// Opens the Trip card sheet (M333). [assetIds] are the trip's photos to pick
/// from; none are selected at first. [onShared] gets the share outcome.
/// [title] and [shareText] override the sheet title and the message sent
/// with the card (M369 companion invite).
Future<void> showTripShareSheet(
  BuildContext context, {
  required TripCardData data,
  required List<String> assetIds,
  void Function(ShareResult result)? onShared,
  String? title,
  String? shareText,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder:
      (_) => TripShareSheet(
        data: data,
        assetIds: assetIds,
        onShared: onShared,
        title: title,
        shareText: shareText,
      ),
);

class TripShareSheet extends StatefulWidget {
  const TripShareSheet({
    super.key,
    required this.data,
    required this.assetIds,
    this.onShared,
    this.send = _shareTripCard,
    this.loadPhoto = _loadPhoto,
    this.tempDir,
    this.title,
    this.shareText,
  });

  final TripCardData data;

  /// Sheet title; defaults to "Share your trip".
  final String? title;

  /// Message sent with the card; defaults to [TripCardData.shareText].
  final String? shareText;
  final List<String> assetIds;
  final void Function(ShareResult result)? onShared;
  final TripCardSender send;
  final TripPhotoLoader loadPhoto;

  /// Where the card file is written (tests); defaults to the temp folder.
  final Future<Directory> Function()? tempDir;

  @override
  State<TripShareSheet> createState() => _TripShareSheetState();
}

class _TripShareSheetState extends State<TripShareSheet> {
  ShareCardFormat _format = ShareCardFormat.story;

  /// Picked asset ids, in pick order. Starts empty (privacy: nothing is
  /// pre-selected).
  final List<String> _picked = [];
  final Map<String, ui.Image> _images = {};
  bool _sharing = false;

  String? _previewKey;
  ui.Image? _preview;

  static const _empty = ShareCardData(visitedCodes: <String>{});

  @override
  void dispose() {
    _preview?.dispose();
    for (final i in _images.values) {
      i.dispose();
    }
    super.dispose();
  }

  List<ui.Image> get _pickedImages => [
    for (final id in _picked)
      if (_images[id] != null) _images[id]!,
  ];

  TripCardStyle get _style => TripCardStyle(widget.data, photos: _pickedImages);

  ui.Image _previewImage() {
    final key =
        '${_format.name}/${[for (final id in _picked)
          if (_images.containsKey(id)) id].join(',')}';
    if (_previewKey != key || _preview == null) {
      _preview?.dispose();
      _preview = ShareCardRenderer.renderImage(_style, _empty, _format);
      _previewKey = key;
    }
    return _preview!;
  }

  Future<void> _toggle(String id) async {
    if (_picked.contains(id)) {
      setState(() => _picked.remove(id));
      return;
    }
    if (_picked.length >= TripCardData.maxPhotos) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('Pick up to 4 photos.')));
      return;
    }
    setState(() => _picked.add(id));
    if (_images.containsKey(id)) return;
    final image = await widget.loadPhoto(id);
    if (image == null) return;
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() => _images[id] = image);
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final style = _style;
      final png = await ShareCardRenderer.renderPng(style, _empty, _format);
      final file = await ShareCardRenderer.writeTemp(
        png,
        style,
        _format,
        tempDir: widget.tempDir,
      );
      final result = await widget.send(
        file.path,
        widget.shareText ?? widget.data.shareText,
        origin,
      );
      widget.onShared?.call(result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text("Couldn't make your card. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final maxPreviewH = MediaQuery.sizeOf(context).height * 0.42;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title ?? 'Share your trip',
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxPreviewH),
              child: AspectRatio(
                aspectRatio: _format.aspectRatio,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: RawImage(
                    key: const Key('trip-card-preview'),
                    image: _previewImage(),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<ShareCardFormat>(
              segments: [
                for (final f in ShareCardFormat.values)
                  ButtonSegment(
                    value: f,
                    label: Text(
                      f == ShareCardFormat.story ? 'Story 9:16' : 'Post 4:5',
                    ),
                  ),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            if (widget.assetIds.isNotEmpty) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _picked.isEmpty
                      ? 'Add up to 4 photos (optional)'
                      : '${_picked.length} of 4 photos',
                  style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 76,
                child: ListView.separated(
                  key: const Key('trip-card-photo-picker'),
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.assetIds.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, i) {
                    final id = widget.assetIds[i];
                    final order = _picked.indexOf(id);
                    return TripPhotoPickTile(
                      key: Key('trip-card-pick-$i'),
                      assetId: id,
                      order: order,
                      onTap: () => _toggle(id),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('trip-card-share'),
                onPressed: _sharing ? null : _share,
                icon:
                    _sharing
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.ios_share),
                label: const Text('Share'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Photos stay on your phone unless you share this card. '
              'No location data is included.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// One photo in the pick strip, numbered when picked (M333; reused by the
/// recap photo picker, M349).
class TripPhotoPickTile extends StatelessWidget {
  const TripPhotoPickTile({
    super.key,
    required this.assetId,
    required this.order,
    required this.onTap,
  });

  final String assetId;

  /// Position in the pick order, or -1 when not picked.
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final picked = order >= 0;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: TripPhotoThumb(assetId: assetId, size: 200),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: picked ? cs.primary : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            if (picked)
              Positioned(
                top: 4,
                right: 4,
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: cs.primary,
                  child: Text(
                    '${order + 1}',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
