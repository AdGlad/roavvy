import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:design_forge/design_forge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/emblem_store.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';

SignatureRecipe _pack(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);

/// M315 (owner 2026-12-16): every emblem a country has is its own Flag
/// Emblem tee; emblems are downloaded on demand and cached.
void main() {
  group('EmblemStore', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('emblems'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('downloads an emblem once, then serves it from the cache', () async {
      var calls = 0;
      final store = EmblemStore(
        fetch: (path) async {
          calls++;
          if (path == 'index.json') {
            return Uint8List.fromList(
              utf8.encode(
                '{"SC":["sc_aldabra_giant_tortoise","sc_coco_de_mer"]}',
              ),
            );
          }
          if (path == 'SC/sc_coco_de_mer.svg') {
            return Uint8List.fromList(utf8.encode('<svg/>'));
          }
          return null;
        },
        cacheRoot: () async => tmp,
      );
      final idx = await store.refreshIndex();
      expect(idx!['sc'], ['sc_aldabra_giant_tortoise', 'sc_coco_de_mer']);
      expect(await store.svg('sc_coco_de_mer'), '<svg/>');
      final before = calls;
      expect(await store.svg('sc_coco_de_mer'), '<svg/>');
      expect(calls, before, reason: 'second read comes from the disk cache');
      expect(await store.svg('sc_missing'), isNull);

      // Offline: the cached index still answers.
      final offline = EmblemStore(
        fetch: (_) async => throw const SocketException('offline'),
        cacheRoot: () async => tmp,
      );
      expect((await offline.refreshIndex())!['sc'], hasLength(2));
    });
  });

  group('teesFor', () {
    test('one Flag Emblem tee per emblem, default first, own ids', () {
      final emblem = _pack('flag_emblem');
      final tees = teesFor(
        [emblem],
        'SC',
        emblems: const {
          'sc': [
            'sc_aldabra_giant_tortoise',
            'sc_coco_de_mer',
            'sc_flying_foxes',
          ],
        },
      );
      expect(tees.map((t) => t.pack.id), [
        'flag_emblem',
        'flag_emblem__sc_coco_de_mer',
        'flag_emblem__sc_flying_foxes',
      ]);
      expect(tees[1].recipe.clip!.code, 'sc_coco_de_mer');
      expect(tees[1].pack.title, contains('Coco de mer'));
    });

    test('without an emblem index only the default shows', () {
      final tees = teesFor([_pack('flag_emblem')], 'SC');
      expect(tees, hasLength(1));
    });
  });
}
