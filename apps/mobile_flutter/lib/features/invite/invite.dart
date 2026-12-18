import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/analytics/app_analytics.dart';
import '../world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import '../xp/share_xp.dart';

// Invite friends and travel companions (M369, ADR-199; client side only).
//
// Every invite is a plain share: copy plus one public link. No accounts are
// linked, nothing is uploaded, and the link carries no referral code,
// tracking parameter or personal data. Shared trips and "countries together"
// counts need a backend and a privacy review first; see
// docs/research/travel-companions-design.md.

/// The public site. It links to the App Store, so one link works for every
/// friend. No query parameters: attribution would need a backend.
const String kRoavvyInviteUrl = 'https://www.roavvy.com';

/// The App Store listing (same id as apps/web_marketing/src/site.ts).
const String kRoavvyAppStoreUrl =
    'https://apps.apple.com/app/roavvy/id6760601906';

/// Where an invite was sent from. [id] is the analytics `source` value.
enum InviteSource {
  /// The "Invite friends" row on the share card sheet.
  shareCard('share_card'),

  /// An [InviteCard] on the You tab (M365 places it).
  you('you'),

  /// "Invite who you travelled with" on the trip memory sheet.
  tripCompanion('trip_companion');

  const InviteSource(this.id);
  final String id;
}

/// The referral message: copy plus the public link, nothing personal.
String inviteFriendsText() =>
    'I map my travels from my photos with Roavvy. '
    'Map yours: $kRoavvyInviteUrl';

/// The message sent with a trip card to someone who was on the trip.
/// [countryName] is the trip's country, which the card already shows.
String companionInviteText(String countryName) =>
    'We went to $countryName together. '
    'Map your trips with Roavvy: $kRoavvyInviteUrl';

const kEventInviteShared = 'invite_shared';

/// `invite_shared` with its source only. Goes through [AppAnalytics], so it
/// is a no-op until the user consents (ADR-197).
class InviteAnalytics {
  const InviteAnalytics(this._logger);

  final IAnalyticsLogger _logger;

  Future<void> inviteShared(InviteSource source) =>
      _logger.logEvent(kEventInviteShared, {'source': source.id});
}

final inviteAnalyticsProvider = Provider<InviteAnalytics>(
  (ref) => InviteAnalytics(ref.watch(appAnalyticsProvider)),
);

/// Sends an invite text. Swappable in tests.
typedef InviteSender = Future<ShareResult> Function(String text, Rect? origin);

Future<ShareResult> _shareText(String text, Rect? origin) => Share.share(
  text,
  subject: 'Map your travels with Roavvy',
  sharePositionOrigin: origin,
);

/// Opens the system share sheet with [inviteFriendsText] and logs
/// `invite_shared` unless the user dismissed it.
Future<void> shareInvite(
  BuildContext context,
  InviteAnalytics analytics, {
  required InviteSource source,
  InviteSender? send,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin =
      box == null || !box.hasSize
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
  try {
    final result = await (send ?? _shareText)(inviteFriendsText(), origin);
    if (shareEarnsXp(result)) await analytics.inviteShared(source);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text("Couldn't open sharing. Try again.")),
      );
    }
  }
}

/// A small "Invite friends" card. Reusable: the You tab (M365) places it;
/// [source] says where it sits for analytics.
class InviteCard extends ConsumerWidget {
  const InviteCard({
    super.key,
    this.source = InviteSource.you,
    this.send = _shareText,
  });

  final InviteSource source;
  final InviteSender send;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      key: const Key('invite-card'),
      elevation: 0,
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Icon(Icons.group_add_outlined, color: cs.primary, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invite friends',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Know someone who travels? Send them Roavvy.',
                    style: text.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Builder(
              builder:
                  (btnContext) => FilledButton.tonal(
                    key: const Key('invite-card-share'),
                    onPressed:
                        () => shareInvite(
                          btnContext,
                          ref.read(inviteAnalyticsProvider),
                          source: source,
                          send: send,
                        ),
                    child: const Text('Invite'),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
