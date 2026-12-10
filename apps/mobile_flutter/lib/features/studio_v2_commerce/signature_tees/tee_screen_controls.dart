// M266: the tee page's simpler controls.
//
// - [TeeFaceFlip]: one Front / Back switch on the shirt (plus swipe).
// - [TeePlacementTiles]: "Where it prints" as small shirt pictures, with a
//   Custom tile that opens the zone and print-size controls in a sheet.
// - [TeeMarkRow]: "Roavvy mark under the collar", on = it prints.
// - [TeeBuyBar]: the price and Add to cart, always on screen.
// - [showShirtSizePicker]: the size sheet Add to cart opens when no size is
//   chosen yet.

import 'package:design_studio/design_studio.dart'
    show GarmentKind, GarmentPlacements, PrintLayout, PrintSide, PrintZone;
import 'package:design_studio/garment_mockup.dart'
    show PrintLayoutControls, TeeView;
import 'package:flutter/material.dart';

/// Front / Back, with a dot on each face that prints. Only the faces the
/// garment has are offered; a one-face garment shows nothing.
class TeeFaceFlip extends StatelessWidget {
  const TeeFaceFlip({
    super.key,
    required this.view,
    required this.layout,
    required this.kind,
    required this.onChanged,
  });

  final TeeView view;
  final PrintLayout layout;
  final GarmentKind kind;
  final ValueChanged<TeeView> onChanged;

  @override
  Widget build(BuildContext context) {
    final faces = kind.placements.faces;
    final views = [
      for (final v in const [TeeView.front, TeeView.back])
        if (faces.contains(v.side)) v,
    ];
    if (views.length < 2) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final selected =
        view.side == PrintSide.front ? TeeView.front : TeeView.back;
    return Material(
      color: cs.surface.withValues(alpha: 0.92),
      shape: const StadiumBorder(),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          key: const Key('tee-view'),
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final v in views)
              _FlipSegment(
                key: Key('tee-view-${v.name}'),
                label: v.label,
                selected: v == selected,
                prints: layout.prints(v.side!),
                onTap: () => onChanged(v),
              ),
          ],
        ),
      ),
    );
  }
}

class _FlipSegment extends StatelessWidget {
  const _FlipSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.prints,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool prints;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? cs.onPrimary : cs.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: prints ? '$label, prints' : '$label, blank',
      excludeSemantics: true,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minHeight: 36, minWidth: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: selected ? cs.primary : Colors.transparent,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(color: fg, fontWeight: FontWeight.w600),
              ),
              if (prints) ...[
                const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: selected ? cs.onPrimary : cs.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Where it prints": one picture tile per preset the garment offers, then
/// Custom, which opens the zone and print-size controls in a sheet.
class TeePlacementTiles extends StatelessWidget {
  const TeePlacementTiles({
    super.key,
    required this.layout,
    required this.kind,
    required this.onChanged,
    this.onFocus,
  });

  final PrintLayout layout;
  final GarmentKind kind;
  final ValueChanged<PrintLayout> onChanged;
  final ValueChanged<PrintSide>? onFocus;

  GarmentPlacements get _can => kind.placements;

  Future<void> _openCustom(BuildContext context) async {
    var current = layout;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder:
          (sheet) => StatefulBuilder(
            builder:
                (sheet, setSheet) => SafeArea(
                  child: SingleChildScrollView(
                    key: const Key('tee-custom-sheet'),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Custom print',
                          style: Theme.of(sheet).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose where each side prints and how big. '
                          'The shirt behind updates as you go.',
                          style: Theme.of(sheet).textTheme.bodySmall,
                        ),
                        PrintLayoutControls(
                          key: const Key('tee-layout'),
                          layout: current,
                          kind: kind,
                          showPresets: false,
                          showMark: false,
                          onFocus: onFocus,
                          onChanged: (l) {
                            setSheet(() => current = l);
                            onChanged(l);
                          },
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: const Key('tee-custom-done'),
                          onPressed: () => Navigator.of(sheet).pop(),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preset = layout.preset;
    final custom = preset == null || !_can.presets.contains(preset);
    return SizedBox(
      height: 96,
      child: ListView(
        key: const Key('tee-placements'),
        scrollDirection: Axis.horizontal,
        children: [
          for (final p in _can.presets)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _PlacementTile(
                key: Key('layout-preset-${p.name}'),
                label: p.label,
                front: p.frontZone,
                back: p.backZone,
                selected: p == preset,
                onTap: () {
                  final next = p.applyTo(layout);
                  if (next != layout) onChanged(next);
                  onFocus?.call(
                    p.backZone != null ? PrintSide.back : PrintSide.front,
                  );
                },
              ),
            ),
          _PlacementTile(
            key: const Key('layout-preset-custom'),
            label: 'Custom',
            front: layout.front?.zone,
            back: layout.back?.zone,
            selected: custom,
            icon: Icons.tune,
            onTap: () => _openCustom(context),
          ),
        ],
      ),
    );
  }
}

class _PlacementTile extends StatelessWidget {
  const _PlacementTile({
    super.key,
    required this.label,
    required this.front,
    required this.back,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final PrintZone? front;
  final PrintZone? back;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 84,
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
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
                child:
                    icon != null
                        ? Icon(icon, color: cs.onSurfaceVariant)
                        : CustomPaint(
                          size: Size.infinite,
                          painter: _MiniShirtsPainter(
                            front: front,
                            back: back,
                            shirt: cs.onSurfaceVariant.withValues(alpha: 0.35),
                            ink: cs.primary,
                          ),
                        ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two tiny shirts, front then back, with each printed zone filled in.
class _MiniShirtsPainter extends CustomPainter {
  _MiniShirtsPainter({
    required this.front,
    required this.back,
    required this.shirt,
    required this.ink,
  });

  final PrintZone? front;
  final PrintZone? back;
  final Color shirt;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 2;
    _shirt(canvas, Rect.fromLTWH(0, 0, w, size.height), front);
    _shirt(canvas, Rect.fromLTWH(w, 0, w, size.height), back);
  }

  void _shirt(Canvas canvas, Rect box, PrintZone? zone) {
    // A simple tee: body plus two short sleeves, fitted to the box.
    final h = box.height;
    final bw = h * 0.62;
    final cx = box.center.dx;
    final top = box.top + h * 0.04;
    final body = Rect.fromLTWH(cx - bw / 2, top, bw, h * 0.92);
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
    if (zone == null) return;
    // The 12" x 16" print area sits inside the body, below the collar.
    final area = Rect.fromLTWH(
      body.left + bw * 0.14,
      body.top + h * 0.12,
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
  bool shouldRepaint(_MiniShirtsPainter old) =>
      old.front != front ||
      old.back != back ||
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
  });

  final String? price;
  final String? size;
  final bool adding;
  final VoidCallback? onAdd;
  final VoidCallback? onChangeSize;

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
                    Text(
                      price ?? 'Price at checkout',
                      key: const Key('tee-price'),
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      size == null ? 'Shirt size not chosen' : 'Size $size',
                      key: const Key('tee-bar-size'),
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
                onPressed: adding ? null : onAdd,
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
