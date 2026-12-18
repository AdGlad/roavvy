import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/analytics/app_analytics.dart';
import '../../core/env/app_env.dart';
import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../account/account_deletion_service.dart';
import '../journey/journey_flags.dart';
import '../legal/terms_screen.dart';
import '../commerce_entry/commerce_entry.dart';
import '../sharing/share_token_service.dart';
import 'celebration_mode_tile.dart';
import 'notification_settings_screen.dart';
import 'journey_settings_tiles.dart';

/// Privacy & account settings screen (ADR-042).
///
/// Entry point for sharing management (create / revoke link) and account
/// deletion. Reachable via the MapScreen overflow "Privacy & account" item.
/// Will migrate to the Profile tab in Phase 5.
class PrivacyAccountScreen extends ConsumerStatefulWidget {
  const PrivacyAccountScreen({super.key, this.deleteAccountOverride});

  /// Test hook. When provided, replaces [AccountDeletionService.deleteAccount].
  @visibleForTesting
  final Future<void> Function(String uid, {String? shareToken})?
  deleteAccountOverride;

  @override
  ConsumerState<PrivacyAccountScreen> createState() =>
      _PrivacyAccountScreenState();
}

/// Map sharing links (`roavvy.app/share/…`) have no web page to open yet, so
/// creating new links is off for v1.0. An existing link is still listed so
/// its owner can remove it.
const bool kMapSharingEnabled = false;

class _PrivacyAccountScreenState extends ConsumerState<PrivacyAccountScreen> {
  String? _shareToken;
  bool _loadingToken = true;

  @override
  void initState() {
    super.initState();
    _loadToken();
  }

  Future<void> _loadToken() async {
    final token = await ref.read(visitRepositoryProvider).getShareToken();
    if (!mounted) return;
    setState(() {
      _shareToken = token;
      _loadingToken = false;
    });
  }

  Future<void> _onCreateLink() async {
    final repo = ref.read(visitRepositoryProvider);
    final user = ref.read(authStateProvider).valueOrNull;
    if (user == null || user.isAnonymous) return;

    const service = ShareTokenService();
    final token = await service.getOrCreateToken(repo);
    final visits = await ref.read(effectiveVisitsProvider.future);
    unawaited(service.publishVisits(token, user.uid, visits));

    if (!mounted) return;
    setState(() => _shareToken = token);

    await Share.share('https://roavvy.app/share/$token');
  }

  Future<void> _onRemoveLink() async {
    final token = _shareToken;
    if (token == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Remove your sharing link?'),
            content: const Text(
              'Anyone with your link will no longer be able to view your map. '
              'You can create a new link at any time.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Remove Link'),
              ),
            ],
          ),
    );

    if (confirmed != true || !mounted) return;

    final repo = ref.read(visitRepositoryProvider);
    final user = ref.read(authStateProvider).valueOrNull;
    unawaited(ShareTokenService().revokeToken(token, user?.uid ?? '', repo));
    setState(() => _shareToken = null);
  }

  Future<void> _onDeleteAccount() async {
    // ── First confirmation ──────────────────────────────────────────────────
    final first = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Delete your account?'),
            content: const Text(
              'This will permanently delete:\n'
              '· Your entire travel history\n'
              '· Your achievements\n'
              '· Your public sharing link (if any)\n\n'
              'This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Continue to delete…'),
              ),
            ],
          ),
    );

    if (first != true || !mounted) return;

    // ── Second confirmation ─────────────────────────────────────────────────
    final second = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Are you sure?'),
            content: const Text(
              'Your account and all data will be permanently deleted. '
              'There is no way to recover it.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Delete Account'),
              ),
            ],
          ),
    );

    if (second != true || !mounted) return;

    // ── Loading dialog ──────────────────────────────────────────────────────
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder:
            (_) => const AlertDialog(
              content: Row(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(width: 16),
                  Text('Deleting your account…'),
                ],
              ),
            ),
      ),
    );

    final user = ref.read(authStateProvider).valueOrNull;
    final uid = user?.uid ?? '';
    // Read before deleting: once the Auth account is gone the router replaces
    // this screen, and `ref` can no longer be used after it is unmounted.
    final dataEpoch = ref.read(localDataEpochProvider.notifier);

    try {
      final deleteFn =
          widget.deleteAccountOverride ??
          AccountDeletionService(
            auth: FirebaseAuth.instance,
            firestore: FirebaseFirestore.instance,
            repo: ref.read(visitRepositoryProvider),
            shareTokenService: const ShareTokenService(),
          ).deleteAccount;

      await deleteFn(uid, shareToken: _shareToken);

      // Local data has been wiped — make every cached screen reload empty.
      dataEpoch.state++;

      // Auth deletion succeeded — authStateProvider will emit null and
      // RoavvyApp will navigate to SignInScreen automatically.
      if (mounted) Navigator.of(context).pop(); // dismiss loading dialog
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // dismiss loading dialog

      if (e.code == 'requires-recent-login') {
        await showDialog<void>(
          context: context,
          builder:
              (_) => AlertDialog(
                title: const Text('Sign in required'),
                content: const Text(
                  'For security, Apple requires you to sign in again before '
                  'deleting your account. Sign in with Apple, then return to '
                  'delete your account.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('OK'),
                  ),
                ],
              ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Something went wrong. Please try again.'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop(); // dismiss loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Something went wrong. Please try again.'),
        ),
      );
    }
  }

  /// Debug: the "Wear it" sheet for the newest visited country — or, held
  /// down, for the newest two (the pair sheet). Japan when nothing is
  /// visited yet.
  Future<void> _previewWearIt({bool pair = false}) async {
    final visits = await ref.read(effectiveVisitsProvider.future);
    final sorted = [...visits]..sort(
      (a, b) =>
          (b.firstSeen ?? DateTime(0)).compareTo(a.firstSeen ?? DateTime(0)),
    );
    final codes = [for (final v in sorted) v.countryCode];
    final pick =
        codes.isEmpty
            ? (pair ? ['JP', 'KR'] : ['JP'])
            : codes.take(pair ? 2 : 1).toList();
    if (!mounted) return;
    await CommerceEntry.previewWearIt(context, pick);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & account')),
      body:
          _loadingToken
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                children: [
                  _SectionHeader('Map'),
                  SwitchListTile(
                    title: const Text('Show photos on map'),
                    subtitle: const Text(
                      'Display your photos at their GPS location',
                    ),
                    value: ref.watch(showPhotoThumbnailsProvider),
                    onChanged:
                        (v) =>
                            ref
                                .read(showPhotoThumbnailsProvider.notifier)
                                .state = v,
                  ),
                  // M366: notification settings (ux_v3_structure); M365
                  // moves this into You.
                  if (ref.watch(uxV3FlagsProvider).structure) ...[
                    _SectionHeader('Notifications'),
                    ListTile(
                      key: const Key('notification-settings'),
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Notifications'),
                      subtitle: const Text('Choose what Roavvy sends you'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder:
                                  (_) => const NotificationSettingsScreen(),
                            ),
                          ),
                    ),
                  ],
                  // M329: Celebrations Full/Calm/Off. Always shown (M355
                  // B10): it governs Stats, scan and the recap too, not only
                  // the Journey.
                  _SectionHeader('Celebrations'),
                  const CelebrationModeTile(),
                  // M337: the Journey Quokka guide (phase 2).
                  if (ref.watch(journeyFlagsProvider).phase2)
                    const QuokkaGuideSwitch(),
                  // M340: travel seasons can be hidden.
                  if (ref.watch(journeyFlagsProvider).phase2)
                    const TravelSeasonsSwitch(),
                  if (kMapSharingEnabled || _shareToken != null) ...[
                    _SectionHeader('Sharing'),
                    _shareToken != null
                        ? _activeShareTile()
                        : _inactiveShareTile(),
                  ],
                  if (CommerceEntry.isAvailable(ref)) ...[
                    _SectionHeader('Orders'),
                    _ordersTile(),
                    CommerceEntry.teeSuggestionsSwitch(),
                  ],
                  // M325 / ADR-197: analytics consent. Dev builds only until
                  // the App Store privacy label is updated (M331).
                  if (!AppEnv.current.isProd) ...[
                    _SectionHeader('Analytics'),
                    SwitchListTile(
                      key: const Key('analytics-consent'),
                      title: const Text('Share anonymous usage'),
                      subtitle: const Text(
                        'Which screens you use. Never your places or photos.',
                      ),
                      value:
                          ref.watch(analyticsConsentProvider).valueOrNull ??
                          false,
                      onChanged:
                          (v) => ref
                              .read(analyticsConsentProvider.notifier)
                              .set(v),
                    ),
                  ],
                  _SectionHeader('Account'),
                  _accountIdTile(),
                  _deleteAccountTile(),
                  _SectionHeader('Legal'),
                  _termsTile(),
                  _privacyPolicyTile(),
                  // ADR-187: which backend this build talks to. Shown in every
                  // non-prod build, and in debug prod builds (live data!).
                  if (!AppEnv.current.isProd || kDebugMode) ...[
                    _SectionHeader('About'),
                    ListTile(
                      key: const Key('about-environment'),
                      leading: const Icon(Icons.dns_outlined),
                      title: const Text('Environment'),
                      subtitle: Text(
                        '${AppEnv.current.name} · ${AppEnv.current.projectId}',
                      ),
                    ),
                    // M222: see the "Wear it" tee sheet without finding a
                    // new country. Debug, non-prod builds only.
                    if (kDebugMode &&
                        !AppEnv.current.isProd &&
                        CommerceEntry.isAvailable(ref))
                      ListTile(
                        key: const Key('preview-wear-it'),
                        leading: const Icon(Icons.checkroom_outlined),
                        title: const Text("Preview 'Wear it' sheet"),
                        subtitle: const Text(
                          'Tap: newest country · Hold: newest two',
                        ),
                        onTap: _previewWearIt,
                        onLongPress: () => _previewWearIt(pair: true),
                      ),
                  ],
                ],
              ),
    );
  }

  /// M247: the account's id, to copy for support or to be let into a feature
  /// before everyone (the `feature_flags` allow-lists match it).
  Widget _accountIdTile() {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return const SizedBox.shrink();
    return ListTile(
      key: const Key('account-id'),
      leading: const Icon(Icons.badge_outlined),
      title: const Text('Account ID'),
      subtitle: Text(uid, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.copy, size: 18),
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: uid));
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Account ID copied')));
      },
    );
  }

  Widget _activeShareTile() {
    final preview = 'roavvy.app/share/${_shareToken!.substring(0, 8)}…';
    return ListTile(
      title: const Text('Your map is shared'),
      subtitle: Text(preview),
      trailing: TextButton(
        onPressed: _onRemoveLink,
        style: TextButton.styleFrom(foregroundColor: Colors.red),
        child: const Text('Remove link'),
      ),
    );
  }

  Widget _inactiveShareTile() {
    return ListTile(
      title: const Text('Share your map'),
      subtitle: const Text(
        'Generate a link anyone can use to view your visited countries. '
        'Your name and photos are never included.',
      ),
      trailing: TextButton(
        onPressed: _onCreateLink,
        child: const Text('Create link'),
      ),
    );
  }

  Widget _ordersTile() {
    return ListTile(
      leading: const Icon(Icons.shopping_bag_outlined),
      title: const Text('My orders'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => CommerceEntry.openOrders(context),
    );
  }

  Widget _termsTile() {
    return ListTile(
      leading: const Icon(Icons.gavel_outlined),
      title: const Text('Terms & Conditions'),
      trailing: const Icon(Icons.chevron_right),
      onTap:
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const TermsScreen(requireAccept: false),
            ),
          ),
    );
  }

  Widget _privacyPolicyTile() {
    return ListTile(
      leading: const Icon(Icons.policy_outlined),
      title: const Text('Privacy Policy'),
      onTap:
          () => launchUrl(
            Uri.parse('https://www.roavvy.com/privacy'),
            mode: LaunchMode.externalApplication,
          ),
    );
  }

  Widget _deleteAccountTile() {
    return ListTile(
      leading: const Icon(Icons.delete_forever, color: Colors.red),
      title: const Text('Delete account', style: TextStyle(color: Colors.red)),
      onTap: _onDeleteAccount,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}
