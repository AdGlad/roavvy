import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';

// M372 / ADR-200 (`heritage_v2`): fair guessing. Alias-aware search and the
// "Right country!" chip. Matching still uses site ids.

/// Bundled alias table built by `tools/whs_aliases/build_whs_aliases.py`.
const kWhsAliasesAsset = 'assets/geodata/whs_aliases.json';

/// Partial-credit country chip colour (plan visual notes).
const kRightCountryTeal = Color(0xFF0F9D8A);

/// `siteId → aliases`, merged from the bundled alias table and any `aliases`
/// lists inside `whs_sites.json` (the main source, written by M376; missing or empty lists
/// are fine). A missing alias asset gives an empty table.
final whsAliasesProvider = FutureProvider<Map<String, List<String>>>((
  ref,
) async {
  String? aliasesJson;
  try {
    aliasesJson = await rootBundle.loadString(kWhsAliasesAsset);
  } catch (_) {}
  String? sitesJson;
  try {
    sitesJson = await ref.watch(whsSitesJsonProvider.future);
  } catch (_) {}
  return parseWhsAliases(aliasesJson: aliasesJson, sitesJson: sitesJson);
});

/// Search index over every site name and alias. Null until loaded.
final heritageSearchIndexProvider = Provider<HeritageSearchIndex?>((ref) {
  final sites = ref.watch(allWhsSitesProvider).valueOrNull;
  if (sites == null) return null;
  final aliases = ref.watch(whsAliasesProvider).valueOrNull ?? const {};
  return HeritageSearchIndex(sites, aliases: aliases);
});

/// "Right country! 140 km away".
String rightCountryLabel(double km) => 'Right country! ${km.round()} km away';

/// VoiceOver label for the chip: says plainly that it is not solved.
String rightCountrySemanticsLabel(double km) =>
    'Right country, ${km.round()} kilometres away. Not solved yet.';

/// Teal partial-credit chip for a wrong site in the answer's country. Text
/// and an icon carry the meaning, never colour alone.
class RightCountryChip extends StatelessWidget {
  const RightCountryChip({super.key, required this.distanceKm});

  final double distanceKm;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: rightCountrySemanticsLabel(distanceKm),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: kRightCountryTeal.withValues(alpha: 0.12),
            border: Border.all(color: kRightCountryTeal.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.flag_rounded,
                size: 16,
                color: kRightCountryTeal,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  rightCountryLabel(distanceKm),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: kRightCountryTeal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
