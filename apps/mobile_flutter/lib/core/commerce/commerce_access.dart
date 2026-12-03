import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// Who may see the tees (designs and purchasing): the Firestore feature flag
/// `feature_flags/commerce` (M247, ADR-189).
///
/// ```json
/// { "enabled": false,            // true opens tees to everyone
///   "allowedUids": ["<uid>"],    // these accounts see tees while off
///   "previewDrafts": true }      // and also see designs not yet approved
/// ```
///
/// Only the Admin SDK / console writes it; every signed-in user may read it,
/// so it lists uids only, never emails or other personal data. It
/// can only narrow what the build and Remote Config allow
/// (`commerceRemoteSwitchProvider`).
@immutable
class CommerceAccess {
  const CommerceAccess({required this.open, this.previewDrafts = false});

  /// Nothing shown: no flag document, not signed in, or still loading.
  static const closed = CommerceAccess(open: false);

  /// Whether this account sees tees at all.
  final bool open;

  /// Whether this account also sees draft designs (release builds hide
  /// drafts from everyone else).
  final bool previewDrafts;

  /// The access [data] (the flag document, null when missing) gives [uid].
  factory CommerceAccess.from(Map<String, dynamic>? data, String? uid) {
    if (data == null) return closed;
    final uids = data['allowedUids'];
    final allowed = uid != null && uids is List && uids.contains(uid);
    return CommerceAccess(
      open: data['enabled'] == true || allowed,
      previewDrafts: allowed && data['previewDrafts'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CommerceAccess &&
      other.open == open &&
      other.previewDrafts == previewDrafts;

  @override
  int get hashCode => Object.hash(open, previewDrafts);
}

const String kCommerceFlagCollection = 'feature_flags';
const String kCommerceFlagDoc = 'commerce';

/// The flag document, re-read when the signed-in account changes (the rules
/// only let a signed-in user read it). Null data when it doesn't exist.
final commerceFlagDocProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return FirebaseFirestore.instance
      .collection(kCommerceFlagCollection)
      .doc(kCommerceFlagDoc)
      .snapshots()
      .map((s) => s.data());
});

/// Whether Firebase is running at all. Without it (unit tests, tools) there
/// is no flag to read, and the build setting stays in charge.
final firebaseAvailableProvider = Provider<bool>((ref) {
  try {
    return Firebase.apps.isNotEmpty;
  } catch (_) {
    return false;
  }
});

/// This account's access to tees. Fails closed: loading, a read error or a
/// missing document all mean no tees. [CommerceAccess] `open: true` without
/// Firebase (tests), so the build setting decides there.
final commerceAccessProvider = Provider<CommerceAccess>((ref) {
  if (!ref.watch(firebaseAvailableProvider)) {
    return const CommerceAccess(open: true);
  }
  final doc = ref.watch(commerceFlagDocProvider);
  final data = doc.valueOrNull;
  if (doc.hasError || !doc.hasValue) return CommerceAccess.closed;
  return CommerceAccess.from(data, ref.watch(currentUidProvider));
});
