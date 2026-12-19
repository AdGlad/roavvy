import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import 'heritage_result.dart';

// Widgets for the Heritage Daily v2 result sheet (M373, `heritage_v2`).

/// Star gold from the plan's visual notes.
const kHeritageStarGold = Color(0xFFF5B301);

/// Three stars with an animated fill, one after another. Filled and outline
/// stars are different shapes, so the score never relies on colour. Reduce
/// Motion (or [animate] false, e.g. a restored sheet) shows them filled at
/// once.
class HeritageStarsRow extends StatefulWidget {
  const HeritageStarsRow({super.key, required this.stars, this.animate = true});

  final int stars;
  final bool animate;

  @override
  State<HeritageStarsRow> createState() => _HeritageStarsRowState();
}

class _HeritageStarsRowState extends State<HeritageStarsRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final still = !widget.animate || MediaQuery.of(context).disableAnimations;
    if (still) {
      _ctrl.value = 1;
    } else {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    return Semantics(
      // M374: its own node, so VoiceOver reads "2 of 3 stars" alone.
      container: true,
      label: HeritageScore.semanticsLabel(widget.stars),
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder:
              (context, _) => Row(
                key: const Key('heritage-stars'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < HeritageScore.maxStars; i++)
                    _star(i, outline),
                ],
              ),
        ),
      ),
    );
  }

  Widget _star(int i, Color outline) {
    final earned = i < widget.stars;
    // Each star fills in its own third of the animation.
    final t = ((_ctrl.value * HeritageScore.maxStars) - i).clamp(0.0, 1.0);
    final filled = earned && t > 0;
    final scale = filled ? 0.6 + 0.4 * Curves.easeOutBack.transform(t) : 1.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Transform.scale(
        scale: scale,
        child: Icon(
          filled ? Icons.star_rounded : Icons.star_outline_rounded,
          key: Key(filled ? 'heritage-star-filled' : 'heritage-star-empty'),
          size: 44,
          color: filled ? kHeritageStarGold : outline,
        ),
      ),
    );
  }
}

/// Stars + headline (+ subline) at the top of the result sheet. A miss shows
/// only the calm line.
class HeritageResultHeader extends StatelessWidget {
  const HeritageResultHeader({
    super.key,
    required this.stars,
    required this.cluesSeen,
    required this.siteName,
    required this.animate,
  });

  final int stars;
  final int cluesSeen;
  final String siteName;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sub = heritageResultSubline(stars: stars, cluesSeen: cluesSeen);
    return Column(
      children: [
        if (stars > 0) ...[
          HeritageStarsRow(stars: stars, animate: animate),
          const SizedBox(height: 8),
        ],
        Text(
          heritageResultHeadline(
            stars: stars,
            cluesSeen: cluesSeen,
            siteName: siteName,
          ),
          key: const Key('heritage-result-headline'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.primary,
          ),
        ),
        if (sub != null)
          Text(
            sub,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// The closing beat: "+10 XP" and "Streak +1 · 5 days". Each hides when it
/// has nothing true to say; the row hides when both do.
class HeritageClosingBeat extends StatelessWidget {
  const HeritageClosingBeat({super.key, required this.xp, required this.habit});

  final int xp;
  final HabitStreakResult? habit;

  @override
  Widget build(BuildContext context) {
    final xpLabel = heritageXpLabel(xp);
    final streak = heritageStreakLabel(habit);
    if (xpLabel == null && streak == null) return const SizedBox.shrink();
    return Wrap(
      key: const Key('heritage-closing-beat'),
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        if (xpLabel != null)
          _Pill(
            icon: Icons.bolt_rounded,
            label: xpLabel,
            key: const Key('heritage-xp'),
          ),
        if (streak != null)
          _Pill(
            icon: Icons.local_fire_department_rounded,
            label: streak,
            key: const Key('heritage-streak'),
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Next site in 9h 12m" (local midnight, updated each minute) and the
/// teaser "Tomorrow: somewhere in Africa" (hidden when the region is
/// unknown).
class HeritageNextSiteCountdown extends ConsumerStatefulWidget {
  const HeritageNextSiteCountdown({super.key, this.nextRegion});

  final String? nextRegion;

  @override
  ConsumerState<HeritageNextSiteCountdown> createState() =>
      _HeritageNextSiteCountdownState();
}

class _HeritageNextSiteCountdownState
    extends ConsumerState<HeritageNextSiteCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  /// Ticks on the next minute boundary, then every minute.
  void _schedule() {
    final now = ref.read(heritageClockProvider)();
    final toNextMinute = Duration(
      seconds: 60 - now.second,
      milliseconds: -now.millisecond,
    );
    _timer = Timer(toNextMinute, () {
      if (!mounted) return;
      setState(() {});
      _timer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = ref.watch(heritageClockProvider)();
    final teaser = tomorrowTeaser(widget.nextRegion);
    final left = timeToNextLocalMidnight(now);
    return Column(
      key: const Key('heritage-countdown'),
      children: [
        // M374: VoiceOver reads words, not "9h 12m", as its own node.
        Semantics(
          container: true,
          label: nextSiteSemanticsLabel(left),
          excludeSemantics: true,
          child: Text(
            nextSiteLabel(left),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: 'ArchivoBlack',
            ),
          ),
        ),
        if (teaser != null)
          Text(
            teaser,
            key: const Key('heritage-teaser'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
