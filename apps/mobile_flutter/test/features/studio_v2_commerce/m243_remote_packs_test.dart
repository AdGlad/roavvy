import 'dart:convert';
import 'dart:io';

import 'package:design_studio/design_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/my_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/remote_signature_packs.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';

/// M243: tee designs download from Storage, so new ones need no app update.
const _assets = '../../packages/design_studio/assets/signature/';

String _asset(String name) => File('$_assets$name').readAsStringSync();

Future<String> _bundled(String key) async =>
    _asset(key.substring(SignatureCatalog.bundlePrefix.length));

List<String> _bundledIds() =>
    (jsonDecode(_asset('index.json'))['packs'] as List).cast<String>();

/// A published copy of the bundled packs, as the publish script makes it.
Map<String, String> _published({
  List<String>? ids,
  Map<String, String> extra = const {},
  int schema = 1,
  String rev = 'r1',
}) {
  final list = ids ?? _bundledIds();
  return {
    for (final id in _bundledIds()) '$id.pack.json': _asset('$id.pack.json'),
    ...extra,
    'index.json': jsonEncode({'schema': schema, 'rev': rev, 'packs': list}),
  };
}

/// torn_flag re-published under a new id: a "new design".
String _newPack(String id) {
  final m = jsonDecode(_asset('torn_flag.pack.json')) as Map<String, dynamic>;
  m['id'] = id;
  return jsonEncode(m);
}

void main() {
  late Directory root;
  late Map<String, String> remote;
  late int fetches;

  setUp(() {
    root = Directory.systemTemp.createTempSync('m243');
    remote = {};
    fetches = 0;
  });
  tearDown(() => root.deleteSync(recursive: true));

  SignaturePackStore store({bool throws = false}) => SignaturePackStore(
    fetch: (name) async {
      fetches++;
      if (throws) throw const SocketException('offline');
      return remote[name];
    },
    cacheRoot: () async => root,
    bundled: _bundled,
    includeDrafts: true,
  );

  List<String> ids(SignatureCatalog c) => [for (final p in c.packs) p.id];

  test('with nothing downloaded, the bundled designs show', () async {
    expect(ids(await store().load()), _bundledIds());
  });

  test('a new published design is downloaded and shown', () async {
    remote = _published(
      ids: [..._bundledIds(), 'torn_flag_2'],
      extra: {'torn_flag_2.pack.json': _newPack('torn_flag_2')},
    );
    final s = store();
    expect(await s.refresh(), PackRefreshResult.newDesigns);
    expect(ids(await s.load()), [..._bundledIds(), 'torn_flag_2']);
    // Kept across launches: a fresh store reads the same download.
    expect(ids(await store().load()), contains('torn_flag_2'));
  });

  test('an unchanged index downloads nothing more', () async {
    remote = _published();
    final s = store();
    // Same designs as the bundle: nothing new to show.
    expect(await s.refresh(), PackRefreshResult.upToDate);
    fetches = 0;
    expect(await s.refresh(), PackRefreshResult.upToDate);
    expect(fetches, 1, reason: 'only index.json');
  });

  test('the remote index can remove and reorder designs', () async {
    remote = _published(ids: ['passport_stamp', 'torn_flag'], rev: 'r2');
    final s = store();
    expect(await s.refresh(), PackRefreshResult.updated);
    expect(ids(await s.load()), ['passport_stamp', 'torn_flag']);
  });

  test('a broken upload never replaces working designs', () async {
    remote = _published(
      ids: [..._bundledIds(), 'broken'],
      extra: {'broken.pack.json': '{"id": "broken"}'},
    );
    expect(await store().refresh(), PackRefreshResult.failed);
    expect(ids(await store().load()), _bundledIds());
  });

  test('a pack missing from Storage fails the whole update', () async {
    remote = _published(ids: [..._bundledIds(), 'not_uploaded']);
    expect(await store().refresh(), PackRefreshResult.failed);
    expect(ids(await store().load()), _bundledIds());
  });

  test('designs for a newer app are ignored', () async {
    remote = _published(schema: SignaturePackStore.supportedSchema + 1);
    expect(await store().refresh(), PackRefreshResult.needsNewerApp);
  });

  test('a pack needing a newer engine is skipped, the rest kept', () async {
    remote = _published(
      ids: ['torn_flag', 'future_design', 'passport_stamp'],
      extra: {
        // Not decodable here: it uses a feature this build lacks.
        'future_design.pack.json': '{"id": "future_design", "base": {}}',
      },
    );
    final idx = jsonDecode(remote['index.json']!) as Map<String, dynamic>;
    idx['needs'] = {'future_design': SignaturePackStore.engineLevel + 1};
    remote['index.json'] = jsonEncode(idx);
    final s = store();
    expect(await s.refresh(), PackRefreshResult.updated);
    expect(ids(await s.load()), ['torn_flag', 'passport_stamp']);
    // Same remote index again: nothing to download.
    fetches = 0;
    expect(await s.refresh(), PackRefreshResult.upToDate);
    expect(fetches, 1);
  });

  test(
    'a pack this build can draw is kept even when listed in needs',
    () async {
      remote = _published(ids: ['torn_flag', 'passport_stamp']);
      final idx = jsonDecode(remote['index.json']!) as Map<String, dynamic>;
      idx['needs'] = {'passport_stamp': SignaturePackStore.engineLevel};
      remote['index.json'] = jsonEncode(idx);
      final s = store();
      await s.refresh();
      expect(ids(await s.load()), ['torn_flag', 'passport_stamp']);
    },
  );

  test('offline keeps the last download', () async {
    remote = _published(
      ids: ['torn_flag', 'torn_flag_2'],
      extra: {'torn_flag_2.pack.json': _newPack('torn_flag_2')},
    );
    await store().refresh();
    expect(await store(throws: true).refresh(), PackRefreshResult.failed);
    expect(ids(await store().load()), ['torn_flag', 'torn_flag_2']);
  });

  test('a cache that no longer decodes falls back to the bundle', () async {
    final dir = Directory('${root.path}/signature_packs')..createSync();
    File('${dir.path}/index.json').writeAsStringSync('{"packs": ["gone"]}');
    expect(ids(await store().load()), _bundledIds());
  });

  test('sync reloads the catalog when new designs arrive', () async {
    final s = store();
    final c = ProviderContainer(
      overrides: [signaturePackStoreProvider.overrideWithValue(s)],
    );
    addTearDown(c.dispose);
    final before = await c.read(signatureCatalogProvider.future);
    expect(before!.byId('torn_flag_2'), isNull);

    remote = _published(
      ids: [..._bundledIds(), 'torn_flag_2'],
      extra: {'torn_flag_2.pack.json': _newPack('torn_flag_2')},
    );
    final result = await c.read(signaturePackSyncProvider.notifier).refresh();
    expect(result, PackRefreshResult.newDesigns);
    final after = await c.read(signatureCatalogProvider.future);
    expect(after!.byId('torn_flag_2'), isNotNull);
    expect(c.read(signaturePackSyncProvider), isFalse);
  });

  testWidgets('the refresh button says what it found', (tester) async {
    remote = _published(
      ids: [..._bundledIds(), 'torn_flag_2'],
      extra: {'torn_flag_2.pack.json': _newPack('torn_flag_2')},
    );
    final s = store();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [signaturePackStoreProvider.overrideWithValue(s)],
        child: const MaterialApp(
          home: Scaffold(body: Center(child: CheckForDesignsButton())),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('tees-refresh-designs')));
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('New designs added').evaluate().isNotEmpty) break;
      }
    });
    await tester.pump();
    expect(find.text('New designs added'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('tees-refresh-designs')));
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('You have the latest designs').evaluate().isNotEmpty) {
          break;
        }
      }
    });
    await tester.pump();
    expect(find.text('You have the latest designs'), findsOneWidget);
  });
}
