import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';

// The Heritage Daily learning card (M374, ADR-200, flag `heritage_v2`): the
// result sheet's "lesson". Site photo (credited), one memorable line, "Why
// it's World Heritage" in plain words, then the facts and Learn more.

/// The Wikipedia credit shown under every site photo.
const kHeritagePhotoCredit = '© Wikipedia / CC BY-SA';

class HeritageLearningCard extends StatelessWidget {
  const HeritageLearningCard({
    super.key,
    required this.site,
    required this.countryLabel,
    required this.onLearnMore,
    this.hook,
  });

  final WorldHeritageSite site;

  /// "🇵🇪 Peru".
  final String countryLabel;

  /// The server's memorable line (M376); null falls back to the first
  /// sentence of the description.
  final String? hook;

  final VoidCallback onLearnMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = stripHtmlTags(site.name);
    final line = HeritageLearning.memorableLine(
      hook: hook,
      description: site.shortDescription,
    );
    final why = HeritageLearning.whySentences(site.criteria);
    final hasPhoto = site.imageUrl != null && site.imageUrl!.isNotEmpty;
    final description =
        site.shortDescription == null
            ? null
            : stripHtmlTags(site.shortDescription!).trim();

    return Column(
      key: const Key('heritage-learning-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasPhoto) ...[
          _SitePhoto(imageUrl: site.imageUrl!, siteName: name),
          const SizedBox(height: 12),
        ],
        Semantics(
          header: true,
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          countryLabel,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (line != null) ...[
          const SizedBox(height: 16),
          Semantics(
            container: true,
            label: 'Did you know? $line',
            excludeSemantics: true,
            child: Container(
              key: const Key('heritage-memorable-line'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      line,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (why.isNotEmpty) ...[
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              "Why it's World Heritage",
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
          for (final s in why)
            Padding(
              key: Key('heritage-why-$s'),
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
        const SizedBox(height: 16),
        // The existing facts (criteria now read above, in plain words).
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _FactChip(
              label: site.inscriptionYear.toString(),
              semantics: 'Inscribed ${site.inscriptionYear}',
            ),
            _FactChip(label: _capitalise(site.category)),
            _FactChip(label: site.region),
          ],
        ),
        if (description != null && description.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(description, style: theme.textTheme.bodyMedium),
        ],
        Center(
          child: TextButton(
            key: const Key('challenge-learn-more'),
            onPressed: onLearnMore,
            child: Text(
              'Learn more',
              semanticsLabel: 'Learn more about $name on the UNESCO website',
            ),
          ),
        ),
      ],
    );
  }
}

class _SitePhoto extends StatelessWidget {
  const _SitePhoto({required this.imageUrl, required this.siteName});

  final String imageUrl;
  final String siteName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      image: true,
      label: 'Photo of $siteName. $kHeritagePhotoCredit',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              width: double.infinity,
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder:
                    (_, __, ___) => Container(
                      color: theme.colorScheme.surfaceContainerHigh,
                      child: Icon(
                        Icons.landscape_outlined,
                        color: theme.colorScheme.outline,
                        size: 40,
                      ),
                    ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            kHeritagePhotoCredit,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip({required this.label, this.semantics});

  final String label;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        semanticsLabel: semantics,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

String _capitalise(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
