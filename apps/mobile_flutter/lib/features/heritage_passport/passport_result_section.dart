import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';
import '../badges/badges_providers.dart' show openBadges;
import '../celebration/celebration_mode.dart';
import '../celebration/rewards_seen_store.dart' show surpriseXpKey;
import '../challenge/heritage_result_widgets.dart' show kHeritageStarGold;
import '../xp/xp_event.dart';
import 'passport_providers.dart';
import 'passport_screen.dart';
import 'passport_stamp.dart';

// The stamp moment on the Heritage Daily result sheet (M375, `heritage_v2`),
// below the stars and closing beat: today's site lands as a passport stamp.
// "You've been here!" gets a bigger stamp, a stronger haptic and a link to
// the trip / country; otherwise "Add to wishlist".
//
// | Mode | Stamp lands | Haptic |
// |---|---|---|
// | Full | scale + fade in | light (medium when been here) |
// | Calm | shown still | light (medium when been here) |
// | Off | shown still | none |
//
// Reduce Motion always shows the stamp still. A restored sheet (the game
// ended earlier) never animates or buzzes.

/// The region badge earned today, if today's stamp was the region's 10th
/// distinct site: the badge id; null otherwise.
String? regionBadgeEarnedOn({
  required HeritagePassportView view,
  required String siteId,
  required String date,
}) {
  final region = view.regionOf(siteId);
  if (region == null) return null;
  return view.regionBadgeDates[region] == date
      ? SurpriseBadgeIds.heritageRegion(region)
      : null;
}

/// Sites discovered including today's [siteId] (the history row may land a
/// moment after the sheet opens).
int sitesDiscoveredWithToday(HeritagePassportView? view, String siteId) {
  final ids = {
    for (final s in view?.stamps ?? const <PassportStamp>[]) s.siteId,
  };
  return {...ids, siteId}.length;
}

class HeritagePassportStampSection extends ConsumerStatefulWidget {
  const HeritagePassportStampSection({
    super.key,
    required this.site,
    required this.date,
    required this.stars,
    required this.solved,
    this.animate = true,
  });

  final WorldHeritageSite site;

  /// Local `YYYY-MM-DD` of the day played.
  final String date;
  final int stars;
  final bool solved;

  /// False for a restored sheet: no animation or haptic.
  final bool animate;

  @override
  ConsumerState<HeritagePassportStampSection> createState() =>
      _HeritagePassportStampSectionState();
}

class _HeritagePassportStampSectionState
    extends ConsumerState<HeritagePassportStampSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _land = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );
  bool _landed = false;
  bool _xpChecked = false;

  @override
  void initState() {
    super.initState();
    // Pick up today's history row.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(passportDayRowsProvider);
    });
  }

  @override
  void dispose() {
    _land.dispose();
    super.dispose();
  }

  void _maybeLand(bool beenHere) {
    if (_landed) return;
    _landed = true;
    if (!widget.animate) return;
    final mode = ref.read(celebrationModeProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (mode == CelebrationMode.full && !reduceMotion) {
      _land.forward(from: 0);
    }
    if (mode.haptics) {
      unawaited(
        beenHere ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact(),
      );
    }
  }

  /// Region badges earn the surprise-badge XP once (same key as the scan
  /// flow uses, so never twice).
  void _maybeAwardRegionXp(String? badgeId) {
    if (_xpChecked || badgeId == null) return;
    _xpChecked = true;
    try {
      unawaited(
        ref
            .read(xpNotifierProvider.notifier)
            .awardOnce(
              key: surpriseXpKey(badgeId),
              reason: XpReason.surpriseBadge,
              source: 'heritage_passport:surprise',
            )
            .catchError((_) => 0),
      );
    } catch (_) {
      // No XP store (tests, dev entrypoints).
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matchAsync = ref.watch(beenHereProvider(widget.site.siteId));
    final view = ref.watch(heritagePassportProvider).valueOrNull;
    if (!matchAsync.hasValue && !matchAsync.hasError) {
      return const SizedBox(height: 120);
    }
    final match = matchAsync.valueOrNull;
    final beenHere = match != null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLand(beenHere);
    });
    final badgeId =
        view == null
            ? null
            : regionBadgeEarnedOn(
              view: view,
              siteId: widget.site.siteId,
              date: widget.date,
            );
    if (badgeId != null) _maybeAwardRegionXp(badgeId);
    final count = sitesDiscoveredWithToday(view, widget.site.siteId);
    final stamp = PassportStampFrame(
      imageUrl: widget.site.imageUrl,
      beenHere: beenHere,
      size: beenHere ? 128 : 92,
    );

    return Container(
      key: const Key('passport-stamp-section'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border:
            beenHere ? Border.all(color: kHeritageStarGold, width: 2) : null,
      ),
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _land,
            builder: (_, child) {
              final t = Curves.easeOutBack.transform(_land.value);
              return Opacity(
                opacity: _land.value.clamp(0.0, 1.0),
                child: Transform.scale(scale: 1.6 - 0.6 * t, child: child),
              );
            },
            child: Semantics(
              label: passportStampSemantics(
                siteName: widget.site.name,
                stamp: PassportStamp(
                  siteId: widget.site.siteId,
                  date: widget.date,
                  stars: widget.stars,
                  solved: widget.solved,
                  beenHere: beenHere,
                ),
              ),
              excludeSemantics: true,
              child: stamp,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.approval, color: kPassportInk),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stamp added to your passport',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      sitesDiscoveredLabel(count),
                      key: const Key('passport-result-count'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const Key('passport-open'),
                onPressed: () => openHeritagePassport(context),
                child: const Text('Open passport'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          PassportBeenHereOrWishlist(site: widget.site, match: match),
          if (badgeId != null) ...[
            const SizedBox(height: 8),
            ActionChip(
              key: const Key('passport-region-badge'),
              avatar: const Icon(
                Icons.workspace_premium,
                color: kHeritageStarGold,
              ),
              label: Text(
                'Badge earned: ${heritageRegionBadgeFor(badgeId)?.title ?? 'Region Passport'}',
              ),
              onPressed: () => openBadges(context, focusId: badgeId),
            ),
          ],
        ],
      ),
    );
  }
}
