import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../celebration/scan_celebration_events.dart' show recordTitle;
import '../../journey/records_providers.dart';
import '../../journey/widgets/journey_record_node.dart' show recordValueLabel;

/// Records teal (UX v3 palette): personal records and streak bests.
const Color kRecordsTeal = Color(0xFF0F9D8A);

/// Tile fill: [kRecordsTeal] darkened so white text keeps 4.5:1 contrast.
const Color _kRecordsTileFill = Color(0xFF0B7468);

/// Section title used by the Stats story (M364): "Records", "Badges",
/// "This year", "Details".
class StatsSectionTitle extends StatelessWidget {
  const StatsSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Horizontal row of the user's personal records (M335 [RecordsEngine]),
/// teal tiles in [PersonalRecordIds.all] order. Renders nothing until there
/// is at least one record.
class StatsRecordsRow extends ConsumerWidget {
  const StatsRecordsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(personalRecordsProvider).valueOrNull;
    if (records == null || records.isEmpty) return const SizedBox.shrink();
    final ordered = [
      for (final id in PersonalRecordIds.all)
        if (records[id] != null) records[id]!,
    ];
    return SizedBox(
      key: const Key('stats_records_row'),
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: ordered.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => _RecordTile(record: ordered[i]),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record});

  final PersonalRecord record;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: _kRecordsTileFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kRecordsTeal, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events, size: 14, color: Colors.white),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  recordTitle(record.id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            recordValueLabel(record),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.bold,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}
