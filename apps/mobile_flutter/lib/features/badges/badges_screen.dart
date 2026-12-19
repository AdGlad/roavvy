import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';
import '../../core/providers.dart';
import '../celebration/celebration_mode.dart';
import '../heritage_passport/passport_entry_points.dart';
import '../journey/journey_providers.dart';
import '../journey/widgets/journey_record_node.dart' show JourneyHexagon;
import '../journey/widgets/journey_tokens.dart';
import '../share_card/lit_globe_style.dart' show kShareDisplayFont;
import '../share_card/share_card_sheet.dart';
import '../stats/widgets/achievement_gallery.dart'
    show achievementCategoryColor, achievementCategoryEmoji, achievementEmoji;
import '../travel_timeline/trip_detail_sheet.dart';
import 'badges_model.dart';
import 'badges_providers.dart';

/// Primary deep teal for next steps (UX v3 plan).
const _kPrimaryTeal = Color(0xFF0F6E66);

/// New-badge dot.
const _kNewDot = Color(0xFFE53935);

/// Shares an earned badge. Swappable in tests.
typedef BadgeShareLauncher =
    Future<void> Function(BuildContext context, BadgeEntry badge);

/// The share text for [b].
String badgeShareText(BadgeEntry b) => switch (b.kind) {
  BadgeKind.record =>
    'New personal record: ${b.title}, ${b.description}. Mapped by Roavvy · roavvy.com',
  _ => 'I earned the ${b.title} badge on Roavvy · roavvy.com',
};

/// Opens the existing share-card engine (M305) with the badge's text.
final badgeShareLauncherProvider = Provider<BadgeShareLauncher>(
  (_) =>
      (context, badge) =>
          showShareCardSheet(context, text: badgeShareText(badge)),
);

/// Badges screen (M363, ADR-199): header, Shelf, Records, Surprises, Next up
/// and Locked by category. Open with [openBadges]; [focusId] opens that
/// badge's detail sheet on top.
class BadgesScreen extends ConsumerStatefulWidget {
  const BadgesScreen({super.key, this.focusId});

  static const routeName = '/badges';

  final String? focusId;

  @override
  ConsumerState<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends ConsumerState<BadgesScreen> {
  /// Badges that were new when the screen opened; their dots stay for this
  /// visit (until opened) while the You tab dot clears at once.
  Set<String> _newKeys = const {};
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    // Records / surprises earned outside a scan: award their XP now.
    await ref.read(badgeRewardsSyncProvider).run();
    if (!mounted) return;
    Set<String> unseen;
    try {
      unseen = await ref.read(unseenBadgeKeysProvider.future);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() => _newKeys = unseen);
    if (unseen.isNotEmpty) await markBadgesSeen(ref, unseen);
  }

  void _maybeFocus(BadgesModel model) {
    final id = widget.focusId;
    if (_focused || id == null || id.isEmpty) return;
    _focused = true;
    final entry = model.byId(id);
    if (entry == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openDetail(entry);
    });
  }

  void _openDetail(BadgeEntry b) {
    if (ref.read(celebrationModeProvider).haptics) {
      unawaited(HapticFeedback.selectionClick());
    }
    if (_newKeys.contains(b.seenKey)) {
      setState(() => _newKeys = {..._newKeys}..remove(b.seenKey));
    }
    unawaited(showBadgeDetail(context, b));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(badgesModelProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Badges'),
        // M375 (heritage_v2): link to the Heritage Passport.
        actions: const [HeritagePassportBadgesAction()],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, __) => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text("Couldn't load your badges. Try again later."),
              ),
            ),
        data: (model) {
          _maybeFocus(model);
          return _BadgesBody(
            model: model,
            newKeys: _newKeys,
            onTap: _openDetail,
          );
        },
      ),
    );
  }
}

class _BadgesBody extends StatelessWidget {
  const _BadgesBody({
    required this.model,
    required this.newKeys,
    required this.onTap,
  });

  final BadgesModel model;
  final Set<String> newKeys;
  final ValueChanged<BadgeEntry> onTap;

  @override
  Widget build(BuildContext context) {
    final nextUp = model.nextUp();
    final lockedByCat = model.lockedByCategory;
    return ListView(
      key: const Key('badges-list'),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _Header(model: model),
        _SectionTitle('Shelf', trailing: '${model.shelf.length}'),
        if (model.shelf.isEmpty)
          const _Empty('Your first badge is one trip away.')
        else
          _Grid([
            for (final b in model.shelf)
              _BadgeCell(
                badge: b,
                isNew: newKeys.contains(b.seenKey),
                onTap: () => onTap(b),
              ),
          ]),
        _SectionTitle('Records', trailing: '${model.records.length}'),
        if (model.records.isEmpty)
          const _Empty('Records appear once your trips have dates.')
        else
          _Row([
            for (final b in model.records)
              _RecordCell(
                badge: b,
                isNew: newKeys.contains(b.seenKey),
                onTap: () => onTap(b),
              ),
          ]),
        _SectionTitle('Surprises', trailing: '${model.surprises.length}'),
        _Row([
          for (final b in model.surprises)
            _BadgeCell(
              badge: b,
              isNew: newKeys.contains(b.seenKey),
              onTap: () => onTap(b),
              emoji: surpriseEmoji(b.id),
              ringColor: JourneyTokens.gold,
            ),
          if (model.hiddenSurprisesLeft > 0)
            _HiddenCell(count: model.hiddenSurprisesLeft),
        ]),
        if (nextUp.isNotEmpty) ...[
          const _SectionTitle('Next up'),
          for (final b in nextUp) _NextUpRow(badge: b, onTap: () => onTap(b)),
        ],
        if (lockedByCat.isNotEmpty) ...[
          _SectionTitle('Locked', trailing: '${model.locked.length}'),
          for (final e in lockedByCat.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                categoryLabel(e.key),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            _Grid([
              for (final b in e.value)
                _BadgeCell(badge: b, isNew: false, onTap: () => onTap(b)),
            ]),
          ],
        ],
      ],
    );
  }
}

/// Category heading for the Locked grid.
String categoryLabel(AchievementCategory c) => switch (c) {
  AchievementCategory.countries => 'Countries',
  AchievementCategory.continents => 'Continents and regions',
  AchievementCategory.trips => 'Trips',
  AchievementCategory.thisYear => 'This year',
  AchievementCategory.heritageSites => 'World Heritage',
};

/// Emblem for a surprise badge.
String surpriseEmoji(String id) {
  if (SurpriseBadgeIds.yearOfYearInTravel(id) != null) return '📖';
  if (SurpriseBadgeIds.slugOfHeritageRegion(id) != null) return '🏛️';
  return switch (id) {
    SurpriseBadgeIds.newYearAbroad => '🎆',
    SurpriseBadgeIds.threeCountriesOneDay => '🏃',
    SurpriseBadgeIds.islandHopper => '🏝️',
    SurpriseBadgeIds.samePlaceTenYears => '🔁',
    _ => '✨',
  };
}

String _emblem(BadgeEntry b) => switch (b.kind) {
  BadgeKind.surprise => surpriseEmoji(b.id),
  BadgeKind.record => '🏆',
  BadgeKind.achievement =>
    b.earned
        ? achievementEmoji(b.id)
        : achievementCategoryEmoji(b.achievement!.category),
};

String fmtBadgeDate(DateTime d) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final l = d.toLocal();
  return '${l.day} ${m[l.month - 1]} ${l.year}';
}

// ── Header ────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.model});

  final BadgesModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final newest = model.newest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '${model.earnedCount}',
            key: const Key('badges-earned-count'),
            style: const TextStyle(
              fontFamily: kShareDisplayFont,
              fontSize: 44,
              height: 1,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('earned', style: theme.textTheme.titleMedium),
                if (newest != null)
                  Text(
                    'Newest: ${newest.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Text(
              trailing!,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// Four cells per row.
class _Grid extends StatelessWidget {
  const _Grid(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth / 4).floorToDouble();
        return Wrap(
          children: [
            for (final child in children) SizedBox(width: w, child: child),
          ],
        );
      },
    ),
  );
}

/// One horizontally scrolling row.
class _Row extends StatelessWidget {
  const _Row(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 132,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        for (final child in children) SizedBox(width: 92, child: child),
      ],
    ),
  );
}

class _NewDot extends StatelessWidget {
  const _NewDot({required this.badgeId});

  final String badgeId;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('badge-new-dot-$badgeId'),
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      color: _kNewDot,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
  );
}

class _BadgeCell extends StatelessWidget {
  const _BadgeCell({
    required this.badge,
    required this.isNew,
    required this.onTap,
    this.emoji,
    this.ringColor,
  });

  final BadgeEntry badge;
  final bool isNew;
  final VoidCallback onTap;
  final String? emoji;
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = badge.achievement?.category;
    final catColor =
        ringColor ??
        (cat == null ? JourneyTokens.gold : achievementCategoryColor(cat));
    final earned = badge.earned;
    return Semantics(
      button: true,
      label: '${badge.title}${earned ? ', earned' : ', locked'}',
      child: InkWell(
        key: Key('badge-cell-${badge.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: catColor.withValues(alpha: earned ? 0.18 : 0.06),
                      border: Border.all(
                        color:
                            earned
                                ? JourneyTokens.gold
                                : catColor.withValues(alpha: 0.3),
                        width: earned ? 2.5 : 1.5,
                      ),
                    ),
                    child: Opacity(
                      opacity: earned ? 1 : 0.5,
                      child: Text(
                        emoji ?? _emblem(badge),
                        style: const TextStyle(fontSize: 26),
                      ),
                    ),
                  ),
                  if (!earned)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Icon(
                        Icons.lock,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (isNew)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: _NewDot(badgeId: badge.id),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                badge.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  fontWeight: earned ? FontWeight.w600 : FontWeight.w400,
                  color:
                      earned
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!earned) ...[
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: badge.fraction,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                  backgroundColor: catColor.withValues(alpha: 0.12),
                  valueColor: const AlwaysStoppedAnimation(_kPrimaryTeal),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordCell extends StatelessWidget {
  const _RecordCell({
    required this.badge,
    required this.isNew,
    required this.onTap,
  });

  final BadgeEntry badge;
  final bool isNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '${badge.title}, ${badge.description}',
      child: InkWell(
        key: Key('badge-cell-${badge.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  const JourneyHexagon(),
                  if (isNew)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: _NewDot(badgeId: badge.id),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                badge.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                badge.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: JourneyTokens.teal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HiddenCell extends StatelessWidget {
  const _HiddenCell({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: const Key('badges-hidden-surprises'),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Text(
              '?',
              style: TextStyle(
                fontFamily: kShareDisplayFont,
                fontSize: 24,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$count hidden',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _NextUpRow extends StatelessWidget {
  const _NextUpRow({required this.badge, required this.onTap});

  final BadgeEntry badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      key: Key('badge-next-${badge.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Text(_emblem(badge), style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    howToEarn(badge),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: badge.fraction,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    backgroundColor: _kPrimaryTeal.withValues(alpha: 0.12),
                    valueColor: const AlwaysStoppedAnimation(_kPrimaryTeal),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${badge.remaining} to go',
              style: theme.textTheme.labelMedium?.copyWith(
                color: _kPrimaryTeal,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Detail sheet ──────────────────────────────────────────────────────────────

/// Opens [badge]'s detail sheet: emblem, date earned, the trip it was earned
/// on (opens that trip's Journey sheet), Share, and the next badge in the
/// series.
Future<void> showBadgeDetail(BuildContext context, BadgeEntry badge) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => BadgeDetailSheet(badge: badge),
    );

class BadgeDetailSheet extends ConsumerWidget {
  const BadgeDetailSheet({super.key, required this.badge});

  final BadgeEntry badge;

  TripRecord? _trip(WidgetRef ref) {
    final trips = ref.watch(tripListProvider).valueOrNull;
    if (trips == null || trips.isEmpty) return null;
    String? id = badge.tripIds.isNotEmpty ? badge.tripIds.last : null;
    if (id == null && badge.kind == BadgeKind.achievement && badge.earned) {
      try {
        final items = ref.watch(journeyModelProvider).valueOrNull?.items;
        if (items != null) id = anchorTripIdFor(items, badge.id);
      } catch (_) {
        // No Journey inputs (tests, dev entrypoints): no trip link.
      }
    }
    if (id == null) return null;
    for (final t in trips) {
      if (t.id == id) return t;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final model = ref.watch(badgesModelProvider).valueOrNull;
    final next = model?.nextInSeries(badge);
    final trip = badge.earned ? _trip(ref) : null;
    final isRecord = badge.kind == BadgeKind.record;
    return SingleChildScrollView(
      key: const Key('badge-detail-sheet'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isRecord)
            const JourneyHexagon()
          else
            Container(
              width: 88,
              height: 88,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: JourneyTokens.gold.withValues(
                  alpha: badge.earned ? 0.18 : 0.06,
                ),
                border: Border.all(
                  color:
                      badge.earned
                          ? JourneyTokens.gold
                          : theme.colorScheme.outlineVariant,
                  width: 3,
                ),
              ),
              child: Opacity(
                opacity: badge.earned ? 1 : 0.5,
                child: Text(
                  _emblem(badge),
                  style: const TextStyle(fontSize: 44),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            badge.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            badge.earned
                ? '${isRecord ? 'Set' : 'Earned'} ${fmtBadgeDate(badge.earnedAt!)}'
                : 'Locked',
            key: const Key('badge-detail-date'),
            style: theme.textTheme.labelLarge?.copyWith(
              color: badge.earned ? JourneyTokens.teal : theme.hintColor,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            badge.earned
                ? badge.description
                : 'How to earn: ${howToEarn(badge)}',
            key: const Key('badge-detail-how'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          if (!badge.earned) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: badge.fraction,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: _kPrimaryTeal.withValues(alpha: 0.12),
              valueColor: const AlwaysStoppedAnimation(_kPrimaryTeal),
            ),
          ],
          if (trip != null) ...[
            const SizedBox(height: 16),
            ListTile(
              key: const Key('badge-detail-trip'),
              contentPadding: EdgeInsets.zero,
              leading: Text(
                _flag(trip.countryCode),
                style: const TextStyle(fontSize: 28),
              ),
              title: Text(
                'Earned on your trip to '
                '${kCountryNames[trip.countryCode.toUpperCase()] ?? trip.countryCode}',
              ),
              subtitle: Text(fmtBadgeDate(trip.startedOn)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                final nav = Navigator.of(context);
                nav.pop();
                showModalBottomSheet<void>(
                  context: nav.context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder:
                      (_) => TripDetailSheet(trip: trip, isFirstVisit: false),
                );
              },
            ),
          ],
          if (badge.earned) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('badge-share'),
                style: FilledButton.styleFrom(
                  backgroundColor: _kPrimaryTeal,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed:
                    () => ref.read(badgeShareLauncherProvider)(context, badge),
                icon: const Icon(Icons.ios_share),
                label: const Text('Share'),
              ),
            ),
          ],
          if (next != null) ...[
            const SizedBox(height: 16),
            const Divider(),
            ListTile(
              key: const Key('badge-detail-next'),
              contentPadding: EdgeInsets.zero,
              leading: Text(
                _emblem(next),
                style: const TextStyle(fontSize: 26),
              ),
              title: Text('Next: ${next.title}'),
              subtitle: Text(
                next.earned
                    ? 'Earned ${fmtBadgeDate(next.earnedAt!)}'
                    : '${next.remaining} to go',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                final nav = Navigator.of(context);
                nav.pop();
                unawaited(showBadgeDetail(nav.context, next));
              },
            ),
          ],
        ],
      ),
    );
  }

  static String _flag(String iso) {
    final cc = iso.toUpperCase();
    if (cc.length != 2) return '🏳️';
    const base = 0x1F1E6;
    return String.fromCharCode(base + cc.codeUnitAt(0) - 65) +
        String.fromCharCode(base + cc.codeUnitAt(1) - 65);
  }
}
