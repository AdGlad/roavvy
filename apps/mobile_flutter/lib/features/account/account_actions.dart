import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/firestore_sync_service.dart';

/// Account actions shared by the Map ⋯ menu and the You tab (M365).

/// Signs out and wipes every local table, so the next account signed in on
/// this device starts empty instead of seeing (and syncing) this account's
/// data. Unsynced changes are flushed first; the account's data comes back
/// from Firestore when it signs in again.
///
/// Callers ask an anonymous user first (`confirmSignOutIfAnonymous`, M356).
Future<void> signOutAndWipe(WidgetRef ref) async {
  final dataEpoch = ref.read(localDataEpochProvider.notifier);
  final visitRepo = ref.read(visitRepositoryProvider);
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid != null) {
    try {
      await FirestoreSyncService()
          .flushDirty(
            uid,
            visitRepo,
            achievementRepo: ref.read(achievementRepositoryProvider),
            tripRepo: ref.read(tripRepositoryProvider),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      // ignore: avoid_print
      print('[roavvy] sign-out flush failed (continuing): $e');
    }
  }
  await visitRepo.wipeAllLocalData();
  await FirebaseAuth.instance.signOut();
  dataEpoch.state++;
}

/// Asks, then removes every scanned and manually added country.
Future<void> confirmAndClearTravelHistory(
  BuildContext context,
  WidgetRef ref,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (_) => AlertDialog(
          title: const Text('Delete all travel history?'),
          content: const Text(
            'This will remove all scanned and manually added countries.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const Key('clear-history-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
  );
  if (confirmed != true) return;
  await ref.read(visitRepositoryProvider).clearAll();
  await ref.read(roavvyDatabaseProvider).resetOnboarding();
  ref.invalidate(effectiveVisitsProvider);
  ref.invalidate(travelSummaryProvider);
  ref.invalidate(tripListProvider); // ADR-081: refresh Journal tab
  ref.invalidate(regionCountProvider); // ADR-082: refresh Stats regions count
  ref.invalidate(countryTripCountsProvider);
  ref.invalidate(earliestVisitYearProvider);
  ref.invalidate(onboardingCompleteProvider);
}
