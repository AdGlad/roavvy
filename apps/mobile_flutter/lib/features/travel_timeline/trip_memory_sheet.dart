import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';
import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../commerce_entry/commerce_entry.dart';
import '../invite/invite.dart';
import '../map/map_photo_viewer.dart';
import '../map/trip_map_screen.dart';
import '../share_card/trip_card_style.dart';
import '../share_card/trip_share_sheet.dart';
import '../visits/trip_edit_sheet.dart';
import '../xp/share_xp.dart';
import '../xp/xp_event.dart';
import 'country_scene_icons.dart';
import 'trip_detail_sheet.dart' show TripFlagHero;
import 'trip_photos.dart';
import '../play/daily_quests.dart' show recordQuestEvent, QuestEvent;

/// Gold for achievements and new finds (M325–M344 colour tokens).
const Color kJourneyGold = Color(0xFFF5B301);

/// The trip memory sheet (M333, ADR-197; behind Journey v2 phase 2): the
/// trip's own photos first, then its stats, then what to do with it, and a
/// single tee row last.
class TripMemoryContent extends ConsumerWidget {
  const TripMemoryContent({
    super.key,
    required this.trip,
    required this.isFirstVisit,
    required this.scrollController,
    this.onViewOnMap,
  });

  final TripRecord trip;
  final bool isFirstVisit;
  final ScrollController scrollController;
  final void Function(String countryCode)? onViewOnMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final cc = trip.countryCode.toUpperCase();
    final countryName = kCountryNames[cc] ?? cc;
    final photos = ref.watch(tripPhotoIdsProvider(trip));
    final places = ref.watch(tripPlaceCountProvider(trip)).valueOrNull ?? 0;
    final unesco =
        ref
            .watch(visitedHeritageProvider)
            .valueOrNull
            ?.where((s) => s.countryCode.toUpperCase() == cc)
            .length ??
        0;
    final card = TripCardData.fromTrip(
      trip,
      isFirstVisit: isFirstVisit,
      unescoCount: unesco,
      placeCount: places,
    );

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.zero,
        children: [
          const _Handle(),
          photos.when(
            loading: () => const SizedBox(height: _kStripHeight),
            error:
                (_, __) => TripFlagHero(
                  key: const Key('trip-flag-hero'),
                  cc: cc,
                  countryName: countryName,
                  scene: countrySceneIcon(cc),
                ),
            data:
                (ids) =>
                    ids.isEmpty
                        ? TripFlagHero(
                          key: const Key('trip-flag-hero'),
                          cc: cc,
                          countryName: countryName,
                          scene: countrySceneIcon(cc),
                        )
                        : TripPhotoStrip(assetIds: ids),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (photos.valueOrNull?.isNotEmpty ?? false)
                        Text(
                          '${flagEmoji(cc)}  $countryName',
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        card.dateRangeLabel,
                        style: text.bodyLarge?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isFirstVisit) const _FirstVisitBadge(),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _StatsRow(
            nights: card.nights,
            photos: trip.photoCount,
            places: places,
            unesco: unesco,
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    key: const Key('trip-share-card'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _shareCard(context, ref, card),
                    icon: const Icon(Icons.ios_share, size: 20),
                    label: const Text('Share trip'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _SmallAction(
                    key: const Key('trip-view-on-map'),
                    icon: Icons.map_outlined,
                    label: 'Map',
                    onTap: () => _viewOnMap(context, cc),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _SmallAction(
                    key: const Key('trip-edit-dates'),
                    icon: Icons.edit_calendar_outlined,
                    label: 'Dates',
                    onTap: () => _editDates(context, cc),
                  ),
                ),
              ],
            ),
          ),
          // M369: invite the people on this trip (structure phase only).
          if (ref.watch(uxV3FlagsProvider).structure)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: OutlinedButton.icon(
                key: const Key('trip-invite-companion'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => _inviteCompanion(context, ref, card),
                icon: const Icon(Icons.group_add_outlined, size: 20),
                label: const Text('Invite who you travelled with'),
              ),
            ),
          const SizedBox(height: 16),
          // Tees last, one compact row, commerce only (ADR-180).
          CommerceEntry.tripTeeRow(
            trip,
            beforeOpen: (c) {
              final nav = Navigator.of(c);
              nav.pop();
              return nav.context;
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _shareCard(
    BuildContext context,
    WidgetRef ref,
    TripCardData card,
  ) async {
    final xp = ref.read(xpNotifierProvider.notifier);
    final ids = ref.read(tripPhotoIdsProvider(trip)).valueOrNull ?? const [];
    await showTripShareSheet(
      context,
      data: card,
      assetIds: ids,
      onShared: (result) {
        // M330: share XP once per trip, only when not dismissed.
        if (shareEarnsXp(result)) {
          recordQuestEvent(ref.read, QuestEvent.shareCompleted);
          xp.awardOnce(
            key: XpAwardKeys.shareTrip(trip.id),
            reason: XpReason.share,
            source: 'journey:tripCard',
          );
        }
      },
    );
  }

  /// M369: the Trip card (only the photos the user picks) plus an invite
  /// line and the public link. No accounts are linked, nothing is uploaded.
  Future<void> _inviteCompanion(
    BuildContext context,
    WidgetRef ref,
    TripCardData card,
  ) async {
    final analytics = ref.read(inviteAnalyticsProvider);
    final ids = ref.read(tripPhotoIdsProvider(trip)).valueOrNull ?? const [];
    await showTripShareSheet(
      context,
      data: card,
      assetIds: ids,
      title: 'Invite who you travelled with',
      shareText: companionInviteText(card.countryName),
      onShared: (result) {
        if (shareEarnsXp(result)) {
          analytics.inviteShared(InviteSource.tripCompanion);
        }
      },
    );
  }

  void _viewOnMap(BuildContext context, String cc) {
    final nav = Navigator.of(context);
    nav.pop();
    final open = onViewOnMap;
    if (open != null) {
      open(cc);
    } else {
      nav.push(
        MaterialPageRoute<void>(builder: (_) => TripMapScreen(trip: trip)),
      );
    }
  }

  Future<void> _editDates(BuildContext context, String cc) async {
    final container = ProviderScope.containerOf(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TripEditSheet(countryCode: cc, existingTrip: trip),
    );
    if (saved != true) return;
    container.invalidate(tripListProvider);
    // The sheet shows the old dates; close it so the journey re-reads.
    if (context.mounted) Navigator.of(context).pop();
  }
}

const double _kStripHeight = 240;

/// Swipeable, full-width thumbnails of the trip's photos. Tapping one opens
/// the full-screen viewer at that photo.
class TripPhotoStrip extends StatefulWidget {
  const TripPhotoStrip({super.key, required this.assetIds});

  final List<String> assetIds;

  @override
  State<TripPhotoStrip> createState() => _TripPhotoStripState();
}

class _TripPhotoStripState extends State<TripPhotoStrip> {
  final _page = PageController(viewportFraction: 0.88);
  int _current = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ids = widget.assetIds;
    final mq = MediaQuery.of(context);
    // Downscaled to the tile's on-screen size, never the original.
    final px = (mq.size.width * 0.88 * mq.devicePixelRatio).clamp(300, 1200);
    return SizedBox(
      key: const Key('trip-photo-strip'),
      height: _kStripHeight,
      child: Stack(
        children: [
          PageView.builder(
            controller: _page,
            padEnds: false,
            itemCount: ids.length,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder:
                (context, i) => Padding(
                  padding: EdgeInsets.fromLTRB(i == 0 ? 16 : 4, 8, 4, 0),
                  child: GestureDetector(
                    key: Key('trip-photo-$i'),
                    onTap:
                        () => Navigator.of(context).push(
                          MapPhotoViewer.route(assetIds: ids, initialIndex: i),
                        ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: TripPhotoThumb(assetId: ids[i], size: px.round()),
                    ),
                  ),
                ),
          ),
          if (ids.length > 1)
            Positioned(
              top: 16,
              right: 24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    '${_current + 1} / ${ids.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.nights,
    required this.photos,
    required this.places,
    required this.unesco,
  });

  final int nights;
  final int photos;
  final int places;
  final int unesco;

  @override
  Widget build(BuildContext context) {
    final tiles = <(String, String, IconData, Key)>[
      nights == 0
          ? ('1', 'day trip', Icons.wb_sunny_outlined, const Key('stat-nights'))
          : (
            '$nights',
            nights == 1 ? 'night' : 'nights',
            Icons.nights_stay_outlined,
            const Key('stat-nights'),
          ),
      if (photos > 0)
        (
          '$photos',
          photos == 1 ? 'photo' : 'photos',
          Icons.photo_outlined,
          const Key('stat-photos'),
        ),
      if (places > 0)
        (
          '$places',
          places == 1 ? 'region' : 'regions',
          Icons.place_outlined,
          const Key('stat-places'),
        ),
      if (unesco > 0)
        (
          '$unesco',
          'UNESCO',
          Icons.account_balance_outlined,
          const Key('stat-unesco'),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                key: tiles[i].$4,
                value: tiles[i].$1,
                label: tiles[i].$2,
                icon: tiles[i].$3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
  });

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(height: 4),
          Text(
            value,
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _FirstVisitBadge extends StatelessWidget {
  const _FirstVisitBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('trip-first-visit'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: kJourneyGold,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 16, color: Colors.black87),
          SizedBox(width: 4),
          Text(
            'First visit',
            style: TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: cs.primary),
              const SizedBox(height: 2),
              Text(label, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}
