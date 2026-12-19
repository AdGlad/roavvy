import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';
import '../challenge/heritage_result_widgets.dart' show kHeritageStarGold;
import '../challenge/practice/practice_screen.dart';
import 'heritage_wishlist.dart';
import 'passport_navigation.dart';
import 'passport_providers.dart';
import 'passport_stamp.dart';

// The Heritage Passport screen (M375, ADR-200 §5, `heritage_v2`): every site
// met in Heritage Daily as a stamp, grouped by UNESCO region.

/// Which stamps the passport shows.
enum PassportFilter { all, solved, beenHere }

extension on PassportFilter {
  String get label => switch (this) {
    PassportFilter.all => 'All met',
    PassportFilter.solved => 'Solved',
    PassportFilter.beenHere => 'Been here',
  };

  bool keeps(PassportStamp s) => switch (this) {
    PassportFilter.all => true,
    PassportFilter.solved => s.solved,
    PassportFilter.beenHere => s.beenHere,
  };
}

/// "52 sites discovered" / "1 site discovered".
String sitesDiscoveredLabel(int n) => '$n site${n == 1 ? '' : 's'} discovered';

/// "3 you've been to".
String beenHereCountLabel(int n) => "$n you've been to";

class HeritagePassportScreen extends ConsumerStatefulWidget {
  const HeritagePassportScreen({super.key});

  static const routeName = '/heritage-passport';

  @override
  ConsumerState<HeritagePassportScreen> createState() =>
      _HeritagePassportScreenState();
}

class _HeritagePassportScreenState
    extends ConsumerState<HeritagePassportScreen> {
  PassportFilter _filter = PassportFilter.all;

  @override
  void initState() {
    super.initState();
    // Fresh rows every time the passport opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(passportDayRowsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(heritagePassportProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Heritage Passport'),
        // M377: practice missed days for more stamps.
        actions: const [PracticeEntryButton()],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, __) => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text("Couldn't open your passport. Try again later."),
              ),
            ),
        data: (view) {
          if (view == null || view.stamps.isEmpty) return const _Empty();
          return _body(context, view);
        },
      ),
    );
  }

  Widget _body(BuildContext context, HeritagePassportView view) {
    final theme = Theme.of(context);
    final wishlist = ref.watch(heritageWishlistProvider).valueOrNull ?? {};
    final shown = view.stamps.where(_filter.keeps);
    final groups = view.byRegion(shown);
    return ListView(
      key: const Key('passport-list'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Semantics(
          header: true,
          child: Text(
            sitesDiscoveredLabel(view.sitesDiscovered),
            key: const Key('passport-count'),
            style: const TextStyle(fontFamily: 'ArchivoBlack', fontSize: 26),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.verified, color: kHeritageStarGold, size: 18),
            const SizedBox(width: 4),
            Text(
              beenHereCountLabel(view.sitesBeenHere),
              key: const Key('passport-been-here-count'),
              style: theme.textTheme.bodyMedium,
            ),
            if (wishlist.isNotEmpty) ...[
              const SizedBox(width: 12),
              const Icon(Icons.bookmark, size: 18, color: kPassportInk),
              const SizedBox(width: 4),
              Text(
                '${wishlist.length} on your wishlist',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        SegmentedButton<PassportFilter>(
          key: const Key('passport-filter'),
          segments: [
            for (final f in PassportFilter.values)
              ButtonSegment(value: f, label: Text(f.label)),
          ],
          selected: {_filter},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _filter = s.first),
        ),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _filter == PassportFilter.beenHere
                  ? "No stamps from places you've been yet."
                  : 'No stamps here yet.',
              textAlign: TextAlign.center,
            ),
          ),
        for (final e in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(
              '${e.key} · ${e.value.length}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.62,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final s in e.value)
                PassportStampTile(
                  stamp: s,
                  site: view.sites[s.siteId],
                  onTap: () => _openStamp(context, view, s),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _openStamp(
    BuildContext context,
    HeritagePassportView view,
    PassportStamp s,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder:
          (_) => PassportStampDetail(
            stamp: s,
            site: view.sites[s.siteId],
            match: view.matches[s.siteId],
          ),
    );
  }
}

/// A stamp's sheet: the big stamp, then "You've been here!" with a link or
/// "Add to wishlist".
class PassportStampDetail extends ConsumerWidget {
  const PassportStampDetail({
    super.key,
    required this.stamp,
    required this.site,
    required this.match,
  });

  final PassportStamp stamp;
  final WorldHeritageSite? site;
  final BeenHereMatch? match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = site;
    final country = s == null ? '' : (kCountryNames[s.countryCode] ?? '');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PassportStampFrame(
              imageUrl: s?.imageUrl,
              beenHere: stamp.beenHere,
              size: 140,
            ),
            const SizedBox(height: 4),
            const Text(
              '© Wikipedia / CC BY-SA',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Text(
              s?.name ?? 'World Heritage site',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (country.isNotEmpty) Text(country),
            const SizedBox(height: 4),
            Text(
              '${stamp.solved ? HeritageScore.starLine(stamp.stars) : 'Answer revealed'}'
              ' · ${passportDateLabel(stamp.date)}',
            ),
            const SizedBox(height: 16),
            if (s != null) PassportBeenHereOrWishlist(site: s, match: match),
          ],
        ),
      ),
    );
  }
}

/// "You've been here!" with a link to the trip / country, or the wishlist
/// toggle for a site the user has not been to. Shared by the passport and
/// the result sheet.
class PassportBeenHereOrWishlist extends ConsumerWidget {
  const PassportBeenHereOrWishlist({
    super.key,
    required this.site,
    required this.match,
  });

  final WorldHeritageSite site;
  final BeenHereMatch? match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = match;
    if (m != null) {
      final trip = beenHereTrip(ref, m);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.verified, color: kHeritageStarGold),
              SizedBox(width: 6),
              Text(
                "You've been here!",
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ],
          ),
          TextButton.icon(
            key: const Key('passport-been-here-link'),
            onPressed: () => openBeenHere(context, ref, m),
            icon: const Icon(Icons.arrow_forward),
            label: Text(beenHereLinkLabel(m, trip: trip)),
          ),
        ],
      );
    }
    final wishlist = ref.watch(heritageWishlistProvider).valueOrNull ?? {};
    final saved = wishlist.contains(site.siteId);
    return OutlinedButton.icon(
      key: const Key('passport-wishlist'),
      onPressed:
          () => ref.read(heritageWishlistProvider.notifier).toggle(site.siteId),
      icon: Icon(saved ? Icons.bookmark : Icons.bookmark_add_outlined),
      label: Text(saved ? 'On your wishlist' : 'Add to wishlist'),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: Text(
        'Play Heritage Daily to collect your first stamp. Every site you '
        'meet, solved or revealed, lands here.',
        textAlign: TextAlign.center,
      ),
    ),
  );
}
