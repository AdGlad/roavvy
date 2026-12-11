import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// Who may see the tees (designs and purchasing): the Firestore feature flag
/// `feature_flags/commerce` (M247, ADR-189).
///
/// ```json
/// { "enabled": false,                        // master switch for everyone
///   "allowedCountries": ["AU", "GB", "NZ"],  // M271: when on, only these
///   "allowedUids": ["<uid>"],                // always: any country, even off
///   "previewDrafts": true }                  // listed accounts see drafts
/// ```
///
/// With `enabled` on, tees show where the phone's region is listed (no list,
/// or an empty one: everywhere), and can be bought for a ship-to country in
/// the list ([canShipTo]). The server applies the same list to the order.
///
/// Only the Admin SDK / console writes it; every signed-in user may read it,
/// so it lists uids only, never emails or other personal data. It
/// can only narrow what the build and Remote Config allow
/// (`commerceRemoteSwitchProvider`).
@immutable
class CommerceAccess {
  const CommerceAccess({
    required this.open,
    this.previewDrafts = false,
    this.allowedCountries,
  });

  /// Nothing shown: no flag document, not signed in, or still loading.
  static const closed = CommerceAccess(open: false);

  /// Whether this account sees tees at all.
  final bool open;

  /// Whether this account also sees draft designs (release builds hide
  /// drafts from everyone else).
  final bool previewDrafts;

  /// M271: the countries tees can be bought for; null means any (no list,
  /// or a listed account).
  final List<String>? allowedCountries;

  /// Whether a tee can be bought shipping to [country].
  bool canShipTo(String country) =>
      allowedCountries == null ||
      allowedCountries!.contains(country.toUpperCase());

  /// The access [data] (the flag document, null when missing) gives [uid].
  /// [region] is the phone's region (ISO alpha-2).
  factory CommerceAccess.from(
    Map<String, dynamic>? data,
    String? uid, {
    String? region,
  }) {
    if (data == null) return closed;
    final uids = data['allowedUids'];
    final allowed = uid != null && uids is List && uids.contains(uid);
    if (allowed) {
      return CommerceAccess(
        open: true,
        previewDrafts: data['previewDrafts'] == true,
      );
    }
    if (data['enabled'] != true) return closed;
    final list = data['allowedCountries'];
    final countries =
        list is List && list.isNotEmpty
            ? [for (final c in list) '$c'.toUpperCase()]
            : null;
    return CommerceAccess(
      open:
          countries == null ||
          region == null ||
          countries.contains(region.toUpperCase()),
      allowedCountries: countries,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CommerceAccess &&
      other.open == open &&
      other.previewDrafts == previewDrafts &&
      listEquals(other.allowedCountries, allowedCountries);

  @override
  int get hashCode =>
      Object.hash(open, previewDrafts, Object.hashAll(allowedCountries ?? []));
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
  return CommerceAccess.from(
    data,
    ref.watch(currentUidProvider),
    region: deviceRegionCode(),
  );
});

/// The phone's region (ISO 3166-1 alpha-2) from its locale, e.g. "en_AU" →
/// "AU"; "AU" when the locale has no region.
String deviceRegionCode() {
  final parts = Platform.localeName.split(RegExp(r'[_\-]'));
  if (parts.length >= 2) {
    final code = parts.last.toUpperCase();
    if (RegExp(r'^[A-Z]{2}$').hasMatch(code)) return code;
  }
  return 'AU';
}
