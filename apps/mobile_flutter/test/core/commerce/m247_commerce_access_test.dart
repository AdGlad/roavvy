import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart' show SignatureCatalog;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_access.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';

/// M247 — the Firestore feature flag `feature_flags/commerce` decides who
/// sees tees (designs and purchasing) in a commerce build.
const _owner = 'owner-uid';

ProviderContainer _container({
  required Stream<Map<String, dynamic>?> flag,
  String? uid = _owner,
  bool build = true,
}) {
  final User? user = uid == null ? null : MockUser(uid: uid);
  final c = ProviderContainer(
    overrides: [
      commerceBuildProvider.overrideWithValue(build),
      firebaseAvailableProvider.overrideWithValue(true),
      authStateProvider.overrideWith((ref) => Stream.value(user)),
      commerceFlagDocProvider.overrideWith((ref) => flag),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// Lets the auth and flag streams deliver.
Future<void> _settle(ProviderContainer c) async {
  c.listen(commerceEnabledProvider, (_, __) {});
  c.listen(showDraftDesignsProvider, (_, __) {});
  await c.read(authStateProvider.future);
  await c.read(commerceFlagDocProvider.future);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('CommerceAccess.from', () {
    test('no document: closed', () {
      expect(CommerceAccess.from(null, _owner), CommerceAccess.closed);
    });

    test('off for everyone, on for the listed account with drafts', () {
      final data = {
        'enabled': false,
        'allowedUids': [_owner],
        'previewDrafts': true,
      };
      expect(
        CommerceAccess.from(data, _owner),
        const CommerceAccess(open: true, previewDrafts: true),
      );
      expect(CommerceAccess.from(data, 'someone-else'), CommerceAccess.closed);
      expect(CommerceAccess.from(data, null), CommerceAccess.closed);
    });

    test('on for everyone: drafts stay with the listed accounts', () {
      final data = {
        'enabled': true,
        'allowedUids': [_owner],
        'previewDrafts': true,
      };
      expect(
        CommerceAccess.from(data, 'someone-else'),
        const CommerceAccess(open: true),
      );
      expect(CommerceAccess.from(data, _owner).previewDrafts, isTrue);
    });

    test('a malformed list or a non-bool enabled opens nothing', () {
      expect(
        CommerceAccess.from({'enabled': 'yes', 'allowedUids': _owner}, _owner),
        CommerceAccess.closed,
      );
    });
  });

  group('commerceEnabledProvider', () {
    final ownerOnly = {
      'enabled': false,
      'allowedUids': [_owner],
      'previewDrafts': true,
    };

    test('the listed account sees tees', () async {
      final c = _container(flag: Stream.value(ownerOnly));
      await _settle(c);
      expect(c.read(commerceEnabledProvider), isTrue);
    });

    test('everyone else does not', () async {
      final c = _container(flag: Stream.value(ownerOnly), uid: 'other');
      await _settle(c);
      expect(c.read(commerceEnabledProvider), isFalse);
    });

    test('a missing document, an error or loading: closed', () async {
      final missing = _container(flag: Stream.value(null));
      await _settle(missing);
      expect(missing.read(commerceEnabledProvider), isFalse);

      final error = _container(flag: Stream.error(Exception('denied')));
      error.listen(commerceEnabledProvider, (_, __) {});
      await Future<void>.delayed(Duration.zero);
      expect(error.read(commerceEnabledProvider), isFalse);

      final loading = _container(flag: const Stream.empty());
      expect(loading.read(commerceEnabledProvider), isFalse);
    });

    test('the flag never turns on a build without commerce', () async {
      final c = _container(flag: Stream.value({'enabled': true}), build: false);
      await _settle(c);
      expect(c.read(commerceEnabledProvider), isFalse);
    });

    test('without Firebase (tests, tools) the build decides', () {
      final c = ProviderContainer(
        overrides: [
          commerceBuildProvider.overrideWithValue(true),
          firebaseAvailableProvider.overrideWithValue(false),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(commerceEnabledProvider), isTrue);
    });
  });

  group('draft designs', () {
    SignatureRecipe pack(String id, SignatureStatus status) =>
        SignaturePackCodec.decode(
          File(
            '../../packages/design_studio/assets/signature/$id.pack.json',
          ).readAsStringSync(),
        ).copyWith(
          status: status,
          approvedAt: status == SignatureStatus.approved ? '2026-12-03' : null,
        );

    test('outside release builds every design is offered', () async {
      final c = ProviderContainer(
        overrides: [
          firebaseAvailableProvider.overrideWithValue(false),
          signatureCatalogProvider.overrideWith(
            (ref) async => SignatureCatalog([
              pack('torn_flag', SignatureStatus.draft),
              pack('passport_stamp', SignatureStatus.approved),
            ]),
          ),
        ],
      );
      addTearDown(c.dispose);
      await c.read(signatureCatalogProvider.future);
      // Tests run in debug mode, where drafts always show.
      expect(c.read(showDraftDesignsProvider), isTrue);
      expect(
        [for (final p in c.read(signaturePacksProvider)) p.id],
        ['torn_flag', 'passport_stamp'],
      );
    });

    test('in a release build only a previewing account sees drafts', () async {
      final c = ProviderContainer(
        overrides: [
          showDraftDesignsProvider.overrideWithValue(false),
          signatureCatalogProvider.overrideWith(
            (ref) async => SignatureCatalog([
              pack('torn_flag', SignatureStatus.draft),
              pack('passport_stamp', SignatureStatus.approved),
            ]),
          ),
        ],
      );
      addTearDown(c.dispose);
      await c.read(signatureCatalogProvider.future);
      expect(
        [for (final p in c.read(signaturePacksProvider)) p.id],
        ['passport_stamp'],
      );
    });
  });

  group('M271: the country list', () {
    const flag = {
      'enabled': true,
      'allowedCountries': ['AU', 'GB', 'NZ'],
      'allowedUids': ['owner'],
    };

    test('on: tees show where the phone is in the list', () {
      expect(CommerceAccess.from(flag, 'u1', region: 'GB').open, isTrue);
      expect(CommerceAccess.from(flag, 'u1', region: 'nz').open, isTrue);
      expect(CommerceAccess.from(flag, 'u1', region: 'US').open, isFalse);
    });

    test('and can only be bought for a listed ship-to country', () {
      final a = CommerceAccess.from(flag, 'u1', region: 'AU');
      expect(a.canShipTo('GB'), isTrue);
      expect(a.canShipTo('US'), isFalse);
    });

    test('the listed account: everywhere, any ship-to, even when off', () {
      for (final f in [
        flag,
        {...flag, 'enabled': false},
      ]) {
        final a = CommerceAccess.from(f, 'owner', region: 'US');
        expect(a.open, isTrue);
        expect(a.canShipTo('US'), isTrue);
      }
    });

    test('off: closed for everyone else, whatever the country', () {
      final a = CommerceAccess.from(
        {...flag, 'enabled': false},
        'u1',
        region: 'AU',
      );
      expect(a.open, isFalse);
    });

    test('no list, or an empty one: every country', () {
      for (final f in [
        {'enabled': true},
        {'enabled': true, 'allowedCountries': <String>[]},
      ]) {
        final a = CommerceAccess.from(f, 'u1', region: 'US');
        expect(a.open, isTrue);
        expect(a.canShipTo('US'), isTrue);
      }
    });
  });
}
