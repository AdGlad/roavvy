import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env/app_env.dart';
import '../../core/providers.dart';
import '../../core/theme/theme_mode_provider.dart';
import '../account/account_actions.dart';
import '../auth/save_your_map.dart';
import '../badges/badges_providers.dart';
import '../commerce_entry/commerce_entry.dart';
import '../invite/invite.dart';
import '../journey/records_providers.dart';
import '../legal/terms_screen.dart';
import '../settings/celebration_mode_tile.dart';
import '../settings/notification_settings_screen.dart';
import '../settings/privacy_account_screen.dart';
import '../stats/stats_screen.dart';
import '../stats/stats_story.dart';
import '../xp/level_style.dart';

/// The signed-in account as the You tab shows it (M365).
@immutable
class YouAccount {
  const YouAccount({required this.anonymous, this.name, this.email});

  /// No Apple/Google/email yet: the map lives only on this phone.
  final bool anonymous;
  final String? name;
  final String? email;

  /// The name shown in the header.
  String get displayName {
    if (anonymous) return 'Traveller';
    final n = name?.trim();
    if (n != null && n.isNotEmpty) return n;
    final e = email?.trim();
    if (e != null && e.isNotEmpty) return e.split('@').first;
    return 'Traveller';
  }

  /// The avatar letter.
  String get initial => displayName.characters.first.toUpperCase();
}

/// The account for the You tab; tests override it.
final youAccountProvider = Provider<YouAccount>((ref) {
  final user = ref.watch(userChangesProvider).valueOrNull;
  return YouAccount(
    anonymous: ref.watch(isAnonymousUserProvider),
    name: user?.displayName,
    email: user?.email,
  );
});

const _kGold = Color(0xFFF5B301);
const _kRecordTeal = Color(0xFF0F9D8A);
const _kDisplayFont = 'ArchivoBlack';

/// The You tab (M365, ADR-199, `ux_v3_structure`): profile header (level, XP,
/// badges, records, countries), Save your map when anonymous, Invite, the
/// Stats story (M364) and Settings. Replaces the Stats tab and the account
/// and settings items of the Map ⋯ menu.
class YouScreen extends ConsumerStatefulWidget {
  const YouScreen({super.key, this.onSignOut});

  /// Test hook: replaces [signOutAndWipe] after confirmation.
  @visibleForTesting
  final Future<void> Function()? onSignOut;

  @override
  ConsumerState<YouScreen> createState() => _YouScreenState();
}

class _YouScreenState extends ConsumerState<YouScreen> {
  final _scroll = ScrollController();
  final _anchors = {
    StatsStorySection.records: GlobalKey(debugLabel: 'you-records'),
    StatsStorySection.details: GlobalKey(debugLabel: 'you-details'),
  };

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls to a Stats story section, stepping down until the (lazily
  /// built) section exists.
  Future<void> _scrollTo(StatsStorySection s) async {
    final key = _anchors[s]!;
    for (var i = 0; i < 12 && key.currentContext == null; i++) {
      if (!_scroll.hasClients) return;
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent) break;
      _scroll.jumpTo(
        (pos.pixels + pos.viewportDimension).clamp(0, pos.maxScrollExtent),
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final ctx = key.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(
      ctx,
      duration:
          MediaQuery.of(ctx).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(youAccountProvider);
    return StatsScreen(
      controller: _scroll,
      anchors: _anchors,
      leadingSlivers: [
        const SliverAppBar(title: Text('You'), floating: true, snap: true),
        SliverToBoxAdapter(
          child: _ProfileHeader(
            account: account,
            onBadges: () => openBadges(context),
            onRecords: () => _scrollTo(StatsStorySection.records),
            onCountries: () => _scrollTo(StatsStorySection.details),
          ),
        ),
        if (account.anonymous)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SaveYourMapCard(),
            ),
          ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 20),
            child: InviteCard(source: InviteSource.you),
          ),
        ),
      ],
      trailingSlivers: [
        SliverToBoxAdapter(
          child: YouSettingsSection(account: account, onSignOut: _signOut),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  Future<void> _signOut() async {
    // M356: an anonymous user is warned first (and offered Save your map).
    if (!await confirmSignOutIfAnonymous(context, ref)) return;
    if (widget.onSignOut != null) {
      await widget.onSignOut!();
    } else {
      await signOutAndWipe(ref);
    }
  }
}

// ── Profile header ────────────────────────────────────────────────────────────

class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader({
    required this.account,
    required this.onBadges,
    required this.onRecords,
    required this.onCountries,
  });

  final YouAccount account;
  final VoidCallback onBadges;
  final VoidCallback onRecords;
  final VoidCallback onCountries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final xp = ref.watch(xpNotifierProvider);
    final def = LevelTable.forLevel(xp.level);
    final next = LevelTable.next(xp.level);
    final colour = levelColour(xp.level);
    final badges = ref.watch(badgesModelProvider).valueOrNull?.earnedCount;
    final records = ref.watch(personalRecordsProvider).valueOrNull?.length;
    final countries = ref.watch(effectiveVisitsProvider).valueOrNull?.length;

    return Padding(
      key: const Key('you-header'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                key: const Key('you-avatar'),
                radius: 30,
                backgroundColor: cs.primary,
                foregroundColor: cs.onPrimary,
                child: Text(
                  account.initial,
                  style: const TextStyle(
                    fontFamily: _kDisplayFont,
                    fontSize: 26,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.displayName,
                      key: const Key('you-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account.anonymous
                          ? 'Your map is only on this phone'
                          : 'Your map is saved',
                      key: const Key('you-account-status'),
                      style: text.bodySmall?.copyWith(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _LevelChip(
                      label: '${def.emoji} ${def.name}',
                      level: xp.level,
                      colour: colour,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              key: const Key('you-xp-bar'),
              value: next == null ? 1 : xp.progressFraction.clamp(0.0, 1.0),
              minHeight: 8,
              color: colour,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            next == null
                ? '${xp.totalXp} XP · top level'
                : '${xp.xpToNextLevel} XP to ${next.name}',
            key: const Key('you-xp-to-next'),
            style: text.bodySmall?.copyWith(
              fontSize: 13,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _StatTile(
                key: const Key('you-tile-badges'),
                value: badges,
                label: 'Badges',
                colour: _kGold,
                onTap: onBadges,
              ),
              const SizedBox(width: 10),
              _StatTile(
                key: const Key('you-tile-records'),
                value: records,
                label: 'Records',
                colour: _kRecordTeal,
                onTap: onRecords,
              ),
              const SizedBox(width: 10),
              _StatTile(
                key: const Key('you-tile-countries'),
                value: countries,
                label: 'Countries',
                colour: cs.primary,
                onTap: onCountries,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip({
    required this.label,
    required this.level,
    required this.colour,
  });

  final String label;
  final int level;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('you-level-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colour,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Level $level · $label',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.value,
    required this.label,
    required this.colour,
    required this.onTap,
  });

  final int? value;
  final String label;
  final Color colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Text(
                  value?.toString() ?? '–',
                  style: TextStyle(
                    fontFamily: _kDisplayFont,
                    fontSize: 24,
                    color: colour,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Settings ──────────────────────────────────────────────────────────────────

/// The You tab's Settings: everything that used to sit in the Map ⋯ menu,
/// plus Notifications (M366). Reuses the existing screens and handlers.
class YouSettingsSection extends ConsumerWidget {
  const YouSettingsSection({
    super.key,
    required this.account,
    required this.onSignOut,
  });

  final YouAccount account;
  final Future<void> Function() onSignOut;

  void _push(BuildContext context, Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final cs = Theme.of(context).colorScheme;
    return Column(
      key: const Key('you-settings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Header('Settings'),
        const CelebrationModeTile(),
        ListTile(
          key: const Key('you-notifications'),
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Notifications'),
          subtitle: const Text('Choose what Roavvy sends you'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const NotificationSettingsScreen()),
        ),
        ListTile(
          key: const Key('you-privacy'),
          leading: const Icon(Icons.security),
          title: const Text('Privacy'),
          subtitle: const Text('Photos on the map, sharing, analytics'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const PrivacyAccountScreen()),
        ),
        if (CommerceEntry.isAvailable(ref))
          ListTile(
            key: const Key('you-orders'),
            leading: const Icon(Icons.shopping_bag_outlined),
            title: const Text('Orders'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => unawaited(CommerceEntry.openOrders(context)),
          ),
        ListTile(
          key: const Key('you-account'),
          leading: const Icon(Icons.person_outline),
          title: const Text('Account'),
          subtitle: Text(
            account.anonymous
                ? 'Not saved yet. Save your map'
                : (account.email ?? 'Signed in'),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap:
              account.anonymous
                  ? () => unawaited(showSaveYourMapSheet(context))
                  : () => _push(context, const PrivacyAccountScreen()),
        ),
        ListTile(
          key: const Key('you-legal'),
          leading: const Icon(Icons.gavel_outlined),
          title: const Text('Terms & Conditions'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const TermsScreen(requireAccept: false)),
        ),
        ListTile(
          key: const Key('you-privacy-policy'),
          leading: const Icon(Icons.policy_outlined),
          title: const Text('Privacy Policy'),
          onTap:
              () => launchUrl(
                Uri.parse('https://www.roavvy.com/privacy'),
                mode: LaunchMode.externalApplication,
              ),
        ),
        ListTile(
          key: const Key('you-about'),
          leading: const Icon(Icons.info_outline),
          title: const Text('About'),
          onTap:
              () => showAboutDialog(
                context: context,
                applicationName: 'Roavvy',
                applicationLegalese:
                    AppEnv.current.isProd
                        ? null
                        : '${AppEnv.current.name} · ${AppEnv.current.projectId}',
              ),
        ),
        SwitchListTile(
          key: const Key('you-dark-mode'),
          secondary: Icon(
            isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
          ),
          title: const Text('Dark mode'),
          value: isDark,
          onChanged:
              (on) => ref
                  .read(themeModeProvider.notifier)
                  .setMode(on ? ThemeMode.dark : ThemeMode.light),
        ),
        ListTile(
          key: const Key('you-clear-history'),
          leading: Icon(Icons.delete_outline, color: cs.error),
          title: Text(
            'Clear travel history',
            style: TextStyle(color: cs.error),
          ),
          onTap: () => unawaited(confirmAndClearTravelHistory(context, ref)),
        ),
        ListTile(
          key: const Key('you-sign-out'),
          leading: const Icon(Icons.logout),
          title: const Text('Sign out'),
          onTap: () => unawaited(onSignOut()),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 12,
          color: Theme.of(context).colorScheme.primary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}
