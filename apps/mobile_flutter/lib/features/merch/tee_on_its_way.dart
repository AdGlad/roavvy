import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/ux_v3_flags.dart';
import 'merch_cart_item_card.dart' show cartMockupBackdrop;
import 'merch_share_exporter.dart';

/// M367 (`ux_v3_structure`): the post-purchase share moment. "My Roavvy tee
/// is on its way" with the shirt mockup, a Share button (the merch share
/// pipeline, [MerchShareExporter]) and then "Back to Roavvy".

const String kTeeOnItsWayHeadline = 'My Roavvy tee is on its way';

/// Whether the order screens show the share moment: `ux_v3_structure`.
/// False when there is no [ProviderScope] above [context].
bool teeShareMomentOn(BuildContext context) {
  try {
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(uxV3FlagsProvider).structure;
  } catch (_) {
    return false;
  }
}

/// The shareable card: the mockup on its backdrop, the headline and the
/// Roavvy name. Wrapped in a [RepaintBoundary] under [boundaryKey] so Share
/// captures exactly this.
class TeeOnItsWayCard extends StatelessWidget {
  const TeeOnItsWayCard({
    super.key,
    required this.boundaryKey,
    this.mockupUrl,
    this.mockupBytes,
    this.colour,
  });

  final GlobalKey boundaryKey;
  final String? mockupUrl;
  final Uint8List? mockupBytes;
  final String? colour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    Widget placeholder(BuildContext ctx) => Icon(
      Icons.dry_cleaning_outlined,
      size: 80,
      color: cs.onSurface.withValues(alpha: 0.30),
    );
    final url = mockupUrl;
    final bytes = mockupBytes;
    final Widget mockup =
        url != null
            ? Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (ctx, _, __) => placeholder(ctx),
            )
            : bytes != null
            ? Image.memory(
              bytes,
              fit: BoxFit.contain,
              errorBuilder: (ctx, _, __) => placeholder(ctx),
            )
            : placeholder(context);
    return RepaintBoundary(
      key: boundaryKey,
      child: Container(
        key: const Key('tee-on-its-way-card'),
        width: 300,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 268,
                height: 268,
                color: cartMockupBackdrop(colour),
                child: Center(child: mockup),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              kTeeOnItsWayHeadline,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'roavvy.com',
              style: theme.textTheme.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shares the card under [boundaryKey] as a PNG; text only when the card
/// can't be captured. [origin] anchors the iPad popover.
Future<void> shareTeeOnItsWay(
  BuildContext context,
  GlobalKey boundaryKey, {
  Rect? origin,
}) async {
  const text = '$kTeeOnItsWayHeadline, made with Roavvy 🌍';
  final bytes = await _capture(boundaryKey);
  if (bytes != null) {
    final ok = await MerchShareExporter.share(
      bytes,
      title: kTeeOnItsWayHeadline,
      shareText: text,
      sharePositionOrigin: origin,
      fileName: 'roavvy_tee_on_its_way.png',
    );
    if (ok) return;
  }
  await Share.share(text, sharePositionOrigin: origin);
}

Future<Uint8List?> _capture(GlobalKey key) async {
  try {
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}
