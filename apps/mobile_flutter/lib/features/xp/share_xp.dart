import 'package:share_plus/share_plus.dart';

/// Whether a platform share earns share XP (M330).
///
/// Only a share the user dismissed earns nothing. `unavailable` (the platform
/// cannot report the outcome) counts as completed, matching the Map share,
/// which awards whenever the share sheet returns without an error.
bool shareEarnsXp(ShareResult result) =>
    result.status != ShareResultStatus.dismissed;
