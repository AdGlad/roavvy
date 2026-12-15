// M266: the tee page's simpler controls.
//
// - [TeeDesignSidePicker]: Front design / Back design, naming each.
// - [TeeZonePicker]: where the chosen side's design prints (main, left chest,
//   right chest; main, upper back, collar; or not at all) and how big.
// - [TeeMarkRow]: "Roavvy mark under the collar", on = it prints.
// - [TeeBuyBar]: the price and Add to cart, always on screen.
// - [showShirtSizePicker]: the size sheet Add to cart opens when no size is
//   chosen yet.
// - [showTeeZoom]: the shirt full screen, pinch to zoom.

import 'dart:math' as math;

import 'package:design_studio/design_studio.dart'
    show GarmentKind, PrintLayout, PrintSide, PrintZone;
import 'package:flutter/material.dart';

import '../../merch/shopify_pricing_repository.dart';

/// The tile name for a zone, in the context of its side (M266).
String teeZoneLabel(PrintZone z) => switch (z) {
  PrintZone.fullFront || PrintZone.fullBack => 'Main',
  PrintZone.leftChest => 'Left chest',
  PrintZone.rightChest => 'Right chest',
  PrintZone.upperBack => 'Upper back',
  PrintZone.backNeck => 'Collar',
};

/// Where [side]'s design prints: one picture tile per zone the garment
/// offers on that side, then "None" (not while the other side is blank —
/// a shirt prints something), then that zone's print size.
class TeeZonePicker extends StatelessWidget {
  const TeeZonePicker({
    super.key,
    required this.side,
    required this.layout,
    required this.kind,
    required this.onChanged,
    this.onFocus,
    this.addSideDelta,
    this.removeSideDelta,
  });

  final PrintSide side;
  final PrintLayout layout;
  final GarmentKind kind;
  final ValueChanged<PrintLayout> onChanged;
  final ValueChanged<PrintSide>? onFocus;

  /// M298: what printing this side as well adds (e.g. "+AU$10.00"), shown on
  /// its zones while it prints nothing; null hides it.
  final String? addSideDelta;

  /// M298: what clearing this side saves (e.g. "Save AU$10.00"), shown on
  /// "None" while both sides print; null hides it.
  final String? removeSideDelta;

  void _set(PrintLayout next) {
    if (next != layout) onChanged(next);
    onFocus?.call(side);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final zp = layout.on(side);
    final other = side == PrintSide.front ? layout.back : layout.front;
    final zones = kind.placements.zonesOn(side);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 104,
          child: ListView(
            key: Key('tee-zones-${side.name}'),
            scrollDirection: Axis.horizontal,
            children: [
              for (final z in zones)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _ZoneTile(
                    key: Key('layout-zone-${side.name}-${z.name}'),
                    label: teeZoneLabel(z),
                    side: side,
                    zone: z,
                    selected: zp?.zone == z,
                    delta: zp == null && other != null ? addSideDelta : null,
                    onTap: () => _set(layout.withZone(side, z)),
                  ),
                ),
              _ZoneTile(
                key: Key('layout-zone-${side.name}-none'),
                label: 'None',
                side: side,
                zone: null,
                selected: zp == null,
                delta: zp != null && other != null ? removeSideDelta : null,
                // The last printed side can't be cleared.
                onTap:
                    other == null
                        ? null
                        : () => _set(layout.withZone(side, null)),
              ),
            ],
          ),
        ),
        if (zp != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Print size', style: text.labelLarge),
              Expanded(
                child: Slider(
                  key: Key('layout-size-${side.name}'),
                  min: zp.zone.minScale,
                  max: 1,
                  value: zp.scale,
                  onChangeStart: (_) => onFocus?.call(side),
                  onChanged: (v) => onChanged(layout.withScale(side, v)),
                ),
              ),
              Text(
                layout.sizeLabelFor(side, kind)!,
                key: Key('layout-size-label-${side.name}'),
                style: text.labelMedium,
              ),
            ],
          ),
          if (zp.scale >= 0.999)
            Text(
              'Largest size for ${zp.zone.label.toLowerCase()}',
              style: text.bodySmall?.copyWith(color: muted),
            ),
        ],
      ],
    );
  }
}

class _ZoneTile extends StatelessWidget {
  const _ZoneTile({
    super.key,
    required this.label,
    required this.side,
    required this.zone,
    required this.selected,
    required this.onTap,
    this.delta,
  });

  final String label;
  final PrintSide side;
  final PrintZone? zone;
  final bool selected;
  final VoidCallback? onTap;

  /// M298: the price difference choosing this tile makes, e.g. "+AU$10.00".
  final String? delta;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: delta == null ? label : '$label, $delta',
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled || selected ? 1 : 0.45,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 84,
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            decoration: BoxDecoration(
              color:
                  selected
                      ? cs.primaryContainer
                      : cs.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? cs.primary : cs.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                Expanded(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _MiniShirtPainter(
                      back: side == PrintSide.back,
                      zone: zone,
                      shirt: cs.onSurfaceVariant.withValues(alpha: 0.35),
                      ink: cs.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (delta != null)
                  Text(
                    delta!,
                    key: Key(
                      'layout-zone-delta-${side.name}-${zone?.name ?? 'none'}',
                    ),
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: cs.primary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tiny shirt with [zone] filled in; the back has a higher neckline.
class _MiniShirtPainter extends CustomPainter {
  _MiniShirtPainter({
    required this.back,
    required this.zone,
    required this.shirt,
    required this.ink,
  });

  final bool back;
  final PrintZone? zone;
  final Color shirt;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) => _shirt(canvas, Offset.zero & size);

  void _shirt(Canvas canvas, Rect box) {
    // A simple tee: body plus two short sleeves, fitted to the box.
    final h = box.height;
    // Body width: fits the height, and leaves room for the sleeves.
    final bw = math.min(h * 0.62, box.width / 1.9);
    final cx = box.center.dx;
    final bh = math.min(h * 0.92, bw * 1.45);
    final top = box.top + (h - bh) / 2;
    final body = Rect.fromLTWH(cx - bw / 2, top, bw, bh);
    final sleeve = bw * 0.32;
    final path =
        Path()
          ..moveTo(body.left, body.top)
          ..lineTo(body.left - sleeve, body.top + sleeve * 0.6)
          ..lineTo(body.left - sleeve * 0.55, body.top + sleeve * 1.25)
          ..lineTo(body.left, body.top + sleeve * 0.9)
          ..lineTo(body.left, body.bottom)
          ..lineTo(body.right, body.bottom)
          ..lineTo(body.right, body.top + sleeve * 0.9)
          ..lineTo(body.right + sleeve * 0.55, body.top + sleeve * 1.25)
          ..lineTo(body.right + sleeve, body.top + sleeve * 0.6)
          ..lineTo(body.right, body.top)
          ..close();
    canvas.drawPath(path, Paint()..color = shirt);
    final zone = this.zone;
    if (zone == null) return;
    // The 12" x 16" print area sits inside the body, below the collar.
    final area = Rect.fromLTWH(
      body.left + bw * 0.14,
      body.top + bh * 0.13,
      bw * 0.72,
      bw * 0.72 * 16 / 12,
    );
    final z = zone.areaInches(1);
    final r = Rect.fromLTRB(
      area.left + area.width * z.left / 12,
      area.top + area.height * z.top / 16,
      area.left + area.width * z.right / 12,
      area.top + area.height * z.bottom / 16,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(1.5)),
      Paint()..color = ink,
    );
  }

  @override
  bool shouldRepaint(_MiniShirtPainter old) =>
      old.back != back ||
      old.zone != zone ||
      old.shirt != shirt ||
      old.ink != ink;
}

/// "Roavvy mark under the collar": on = the mark prints (the default). Off
/// is the paid mark-free option. When it can't be changed, the line under it
/// says why.
class TeeMarkRow extends StatelessWidget {
  const TeeMarkRow({
    super.key,
    required this.layout,
    required this.onChanged,
    this.markFreePrice,
    this.markRemovable = true,
  });

  final PrintLayout layout;
  final ValueChanged<PrintLayout> onChanged;
  final String? markFreePrice;
  final bool markRemovable;

  String get _note {
    final blocked = layout.markBlockedReason;
    if (blocked != null) return blocked;
    if (!layout.markPossible) {
      return "The design uses the back neck, so there's no room for the mark";
    }
    if (!layout.brandMark) {
      return markFreePrice == null ? 'Removed' : 'Removed · $markFreePrice';
    }
    if (!markRemovable) return "Removing it isn't available right now";
    return markFreePrice == null
        ? 'A small roavvy.com · turn off to remove'
        : 'A small roavvy.com · remove for $markFreePrice';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final locked = !layout.markPossible || (!markRemovable && layout.brandMark);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Roavvy mark under the collar', style: text.labelLarge),
              Text(
                _note,
                key: const Key('layout-mark-note'),
                style: text.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
        Switch(
          key: const Key('tee-mark'),
          value: layout.printsMark,
          onChanged:
              locked ? null : (on) => onChanged(layout.withBrandMark(on)),
        ),
      ],
    );
  }
}

/// The price and Add to cart, pinned to the bottom of the page.
class TeeBuyBar extends StatelessWidget {
  const TeeBuyBar({
    super.key,
    required this.price,
    required this.size,
    required this.adding,
    required this.onAdd,
    this.onChangeSize,
    this.shipTo,
    this.onShipTo,
    this.delivery,
    this.problem,
    this.dutiesMayApply = false,
    this.sidesLabel,
    this.onWhatsIncluded,
  });

  /// M298: "Front & back" or "One side"; null hides it.
  final String? sidesLabel;

  /// M298: opens the itemised price; null hides "What's included".
  final VoidCallback? onWhatsIncluded;

  final String? price;
  final String? size;
  final bool adding;
  final VoidCallback? onAdd;
  final VoidCallback? onChangeSize;

  /// M270: the ship-to country's name, tappable to change it.
  final String? shipTo;
  final VoidCallback? onShipTo;

  /// e.g. "3–6 days".
  final String? delivery;

  /// Why this shirt can't be bought for the ship-to country; Add to cart is
  /// off while set.
  final String? problem;
  final bool dutiesMayApply;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: cs.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        // M298: follows the options; announced when it
                        // changes.
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            price ?? 'Price at checkout',
                            key: const Key('tee-price'),
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        // M280: one shipping charge per order, worked out
                        // for the whole cart at checkout, so no per-shirt
                        // amount here.
                        if (problem == null)
                          Flexible(
                            child: Text(
                              ' · Shipping calculated at checkout',
                              key: const Key('tee-shipping'),
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                    // Wraps rather than overflowing beside the button.
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (sidesLabel != null)
                          Text(
                            '$sidesLabel · ',
                            key: const Key('tee-bar-sides'),
                            style: text.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        Text(
                          size == null ? 'Shirt size not chosen' : 'Size $size',
                          key: const Key('tee-bar-size'),
                          style: text.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (shipTo != null) ...[
                          Text(
                            ' · ',
                            style: text.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          InkWell(
                            key: const Key('tee-ship-to'),
                            onTap: onShipTo,
                            child: Text(
                              'Ship to $shipTo ▾',
                              style: text.bodySmall?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        if (onWhatsIncluded != null) ...[
                          Text(
                            ' · ',
                            style: text.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          InkWell(
                            key: const Key('tee-whats-included'),
                            onTap: onWhatsIncluded,
                            child: Text(
                              "What's included ⓘ",
                              style: text.bodySmall?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (problem != null)
                      Text(
                        problem!,
                        key: const Key('tee-ship-problem'),
                        style: text.bodySmall?.copyWith(color: cs.error),
                      )
                    else if (delivery != null || dutiesMayApply)
                      Text(
                        [
                          if (delivery != null) 'Arrives in about $delivery',
                          if (dutiesMayApply) 'import tax may apply',
                        ].join(' · '),
                        key: const Key('tee-delivery'),
                        style: text.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              FilledButton(
                key: const Key('tee-add-to-cart'),
                style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
                onPressed: adding || problem != null ? null : onAdd,
                child:
                    adding
                        ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('Adding…'),
                          ],
                        )
                        : const Text('Add to cart'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// M298: "What's included" — the shirt's price line by line, adding up to
/// the price in the buy bar.
Future<void> showWhatsIncluded(
  BuildContext context, {
  required PriceBreakdown breakdown,
  required String garmentLabel,
}) {
  final b = breakdown;
  String money(double v) => MerchPrices.formatAmount(v, b.currency);
  String plus(double v) => MerchPrices.formatDelta(v, b.currency);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) {
      final text = Theme.of(sheet).textTheme;
      final muted = Theme.of(sheet).colorScheme.onSurfaceVariant;
      Widget line(String label, String value, {Key? key, bool bold = false}) {
        final style =
            bold
                ? text.titleMedium?.copyWith(fontWeight: FontWeight.w700)
                : text.bodyLarge;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: style)),
              Text(value, key: key, style: style),
            ],
          ),
        );
      }

      return SafeArea(
        child: Padding(
          key: const Key('tee-included-sheet'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("What's included", style: text.titleLarge),
              const SizedBox(height: 12),
              line(
                '$garmentLabel with one print',
                money(b.base),
                key: const Key('tee-included-base'),
              ),
              if (b.backPrint != null)
                line(
                  'Second print (front & back)',
                  plus(b.backPrint!),
                  key: const Key('tee-included-back'),
                ),
              if (b.sizeExtra > 0.005)
                line(
                  'Size ${b.size}',
                  plus(b.sizeExtra),
                  key: const Key('tee-included-size'),
                ),
              if (b.markFree != null)
                line(
                  'Remove Roavvy mark',
                  plus(b.markFree!),
                  key: const Key('tee-included-mark'),
                ),
              const Divider(height: 20),
              line(
                'Total',
                money(b.total),
                key: const Key('tee-included-total'),
                bold: true,
              ),
              const SizedBox(height: 8),
              Text(
                'Printed on demand by our print partner. Shipping calculated '
                'at checkout.',
                style: text.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The shirt-size sheet: pops the chosen size, or null.
Future<String?> showShirtSizePicker(
  BuildContext context, {
  required List<String> sizes,
  String? current,
}) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  builder:
      (sheet) => SafeArea(
        child: Padding(
          key: const Key('tee-size-sheet'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Shirt size', style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in sizes)
                    ChoiceChip(
                      key: Key('tee-size-sheet-$s'),
                      label: Text(s),
                      selected: s == current,
                      onSelected: (_) => Navigator.of(sheet).pop(s),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
);

/// Front design / Back design: which side the design row and "Where it
/// prints" are for. Each names that side's design, or "Not printed".
class TeeDesignSidePicker extends StatelessWidget {
  const TeeDesignSidePicker({
    super.key = const Key('tee-design-side'),
    required this.side,
    required this.frontTitle,
    required this.backTitle,
    required this.onChanged,
  });

  final PrintSide side;

  /// Null: that side prints nothing.
  final String? frontTitle;
  final String? backTitle;
  final ValueChanged<PrintSide> onChanged;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget label(String face, String? title, PrintSide s) => Column(
      key: Key('tee-design-side-${s.name}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$face design',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        Text(
          title ?? 'Not printed',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: title == null ? muted : null,
            fontStyle: title == null ? FontStyle.italic : null,
          ),
        ),
      ],
    );
    return SegmentedButton<PrintSide>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: PrintSide.front,
          label: label('Front', frontTitle, PrintSide.front),
        ),
        ButtonSegment(
          value: PrintSide.back,
          label: label('Back', backTitle, PrintSide.back),
        ),
      ],
      selected: {side},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

/// The shirt full screen: pinch or double-tap to zoom, drag to look around.
Future<void> showTeeZoom(
  BuildContext context, {
  required Color backdrop,
  required WidgetBuilder builder,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder:
        (page) => Scaffold(
          key: const Key('tee-zoom'),
          backgroundColor: backdrop,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: const Text('Pinch or double-tap to zoom'),
          ),
          body: SafeArea(
            child: TeeZoomable(
              maxScale: 6,
              doubleTap: true,
              child: builder(page),
            ),
          ),
        ),
  ),
);

/// Pinch to zoom [child]; with [doubleTap], double-tap zooms in or back
/// out (not on the page, where a single tap picks a side).
class TeeZoomable extends StatefulWidget {
  const TeeZoomable({
    super.key,
    required this.child,
    this.maxScale = 4,
    this.doubleTap = false,
  });

  final Widget child;
  final double maxScale;
  final bool doubleTap;

  @override
  State<TeeZoomable> createState() => _TeeZoomableState();
}

class _TeeZoomableState extends State<TeeZoomable> {
  final _controller = TransformationController();
  TapDownDetails? _tap;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_controller.value.getMaxScaleOnAxis() > 1.01) {
      _controller.value = Matrix4.identity();
      return;
    }
    final p = _tap?.localPosition ?? Offset.zero;
    const s = 2.5;
    _controller.value =
        Matrix4.identity()
          ..translateByDouble(-p.dx * (s - 1), -p.dy * (s - 1), 0, 1)
          ..scaleByDouble(s, s, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final viewer = InteractiveViewer(
      transformationController: _controller,
      maxScale: widget.maxScale,
      child: widget.child,
    );
    if (!widget.doubleTap) return viewer;
    return GestureDetector(
      onDoubleTapDown: (d) => _tap = d,
      onDoubleTap: _toggle,
      child: viewer,
    );
  }
}
