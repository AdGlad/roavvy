import 'package:flutter/material.dart';

import '../../../share_card/trip_share_sheet.dart' show TripPhotoPickTile;
import '../recap_script.dart' show RecapChoices;

/// The recap's photo picker before sharing (M349): the trip memory sheet's
/// pick tiles (M333) over the year's photos, up to
/// [RecapChoices.kMaxPhotos]. Returns the picked ids in pick order (empty for
/// "No photos"), or null when dismissed (the share is cancelled).
///
/// Only the photos picked here may ever be drawn on a recap card.
Future<List<String>?> showRecapPhotoPicker(
  BuildContext context, {
  required List<String> assetIds,
  List<String> initial = const [],
}) => showModalBottomSheet<List<String>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => RecapPhotoPicker(assetIds: assetIds, initial: initial),
);

class RecapPhotoPicker extends StatefulWidget {
  const RecapPhotoPicker({
    super.key,
    required this.assetIds,
    this.initial = const [],
  });

  final List<String> assetIds;
  final List<String> initial;

  @override
  State<RecapPhotoPicker> createState() => _RecapPhotoPickerState();
}

class _RecapPhotoPickerState extends State<RecapPhotoPicker> {
  late final List<String> _picked =
      [
        for (final id in widget.initial)
          if (widget.assetIds.contains(id)) id,
      ].take(RecapChoices.kMaxPhotos).toList();

  void _toggle(String id) {
    if (_picked.contains(id)) {
      setState(() => _picked.remove(id));
      return;
    }
    if (_picked.length >= RecapChoices.kMaxPhotos) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('Pick up to 4 photos.')));
      return;
    }
    setState(() => _picked.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ids = widget.assetIds;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add your photos', style: text.titleLarge),
          const SizedBox(height: 4),
          Text(
            _picked.isEmpty
                ? 'Pick up to 4 for your cards (optional)'
                : '${_picked.length} of 4 photos',
            style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.45,
            ),
            child: GridView.builder(
              key: const Key('recap_photo_picker'),
              shrinkWrap: true,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: ids.length,
              itemBuilder:
                  (context, i) => TripPhotoPickTile(
                    key: Key('recap_photo_pick_$i'),
                    assetId: ids[i],
                    order: _picked.indexOf(ids[i]),
                    onTap: () => _toggle(ids[i]),
                  ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                key: const Key('recap_photo_none'),
                onPressed: () => Navigator.of(context).pop(const <String>[]),
                child: const Text('No photos'),
              ),
              const Spacer(),
              FilledButton.icon(
                key: const Key('recap_photo_share'),
                onPressed: () => Navigator.of(context).pop([..._picked]),
                icon: const Icon(Icons.ios_share),
                label: const Text('Share'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Only the photos you pick go on your cards. Photos stay on your '
            'phone unless you share.',
            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
