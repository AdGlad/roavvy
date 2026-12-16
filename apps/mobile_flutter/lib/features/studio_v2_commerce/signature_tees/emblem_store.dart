import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:design_forge/design_forge.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// National emblems for the Flag Emblem tees, downloaded on demand and
/// cached (M315, owner 2026-12-16: "download and cache on demand rather
/// than increase the size of the binary").
///
/// Storage holds `emblems/index.json` (`{"SC": ["sc_aldabra_giant_tortoise",
/// "sc_coco_de_mer", …]}`, each country's default first) and
/// `emblems/<CC>/<slug>.svg` (+ `<slug>.detail.svg` for line art), published
/// by `scripts/publish-emblems.sh`. The app keeps the last good index and
/// every emblem it has drawn in its support directory, so a country's
/// emblems are instant (and offline) after the first look. The bundled
/// `assets/emblems/` (each country's default) still covers a first launch
/// with no connection.
class EmblemStore {
  EmblemStore({required this.fetch, required this.cacheRoot});

  /// Reads a Storage object under `emblems/` by relative path; null or a
  /// throw = unavailable.
  final Future<Uint8List?> Function(String path) fetch;

  /// The app support directory (or a temp dir in tests).
  final Future<Directory> Function() cacheRoot;

  static const String remotePrefix = 'emblems/';
  static const String _dir = 'emblems';

  Future<Directory> _cache() async {
    final d = Directory('${(await cacheRoot()).path}/$_dir');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  /// The cached index (no network), or null.
  Future<Map<String, List<String>>?> cachedIndex() async {
    try {
      final f = File('${(await _cache()).path}/index.json');
      if (!f.existsSync()) return null;
      return parseIndex(await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// Downloads the index and caches it; the cached copy when offline.
  Future<Map<String, List<String>>?> refreshIndex() async {
    try {
      final bytes = await fetch('index.json');
      if (bytes != null) {
        final text = utf8.decode(bytes);
        final parsed = parseIndex(text);
        if (parsed != null) {
          await File('${(await _cache()).path}/index.json').writeAsString(text);
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[emblems] index refresh failed: $e');
    }
    return cachedIndex();
  }

  /// The SVG for [key] (`slug` or `slug.detail`): from the disk cache, else
  /// downloaded and cached. Null when it can't be had.
  Future<String?> svg(String key) {
    return _inflight.putIfAbsent(key, () async {
      try {
        final file = File('${(await _cache()).path}/$key.svg');
        if (file.existsSync()) return file.readAsString();
        final cc = key.substring(0, 2).toUpperCase();
        final bytes = await fetch('$cc/$key.svg');
        if (bytes == null || bytes.isEmpty) return null;
        await file.writeAsBytes(bytes, flush: true);
        return utf8.decode(bytes);
      } catch (e) {
        debugPrint('[emblems] $key unavailable: $e');
        return null;
      } finally {
        // Let a failed download be retried later.
        unawaited(Future<void>(() => _inflight.remove(key)));
      }
    });
  }

  final Map<String, Future<String?>> _inflight = {};

  /// `{"SC": [...]}` → `{"sc": [...]}`; null when malformed.
  @visibleForTesting
  static Map<String, List<String>>? parseIndex(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map) return null;
      return {
        for (final e in j.entries)
          if (e.value is List)
            (e.key as String).toLowerCase(): [
              for (final s in e.value as List)
                if (s is String) s,
            ],
      };
    } catch (_) {
      return null;
    }
  }
}

/// Reads an object under `emblems/` from the default Storage bucket.
Future<Uint8List?> storageEmblemFetch(String path) => FirebaseStorage.instance
    .ref('${EmblemStore.remotePrefix}$path')
    .getData(2 * 1024 * 1024)
    .timeout(const Duration(seconds: 15));

final emblemStoreProvider = Provider<EmblemStore>(
  (ref) => EmblemStore(
    fetch: storageEmblemFetch,
    cacheRoot: getApplicationSupportDirectory,
  ),
);

/// Each country's emblems (lowercase ISO → slugs, default first): the cached
/// index at once, then the downloaded one. Empty until either is available,
/// so only the default Flag Emblem shows meanwhile.
final emblemIndexProvider = StreamProvider<Map<String, List<String>>>((
  ref,
) async* {
  final store = ref.watch(emblemStoreProvider);
  final cached = await store.cachedIndex();
  if (cached != null) yield cached;
  final fresh = await store.refreshIndex();
  if (fresh != null) yield fresh;
  if (cached == null && fresh == null) yield const {};
});

/// One Flag Emblem tee per emblem (owner, 2026-12-16): [pack] as it draws
/// [slug] for [cc], under its own id (`flag_emblem__sc_coco_de_mer`) so each
/// emblem is a separate design everywhere the app keys tees by pack id.
SignatureRecipe emblemVariant(SignatureRecipe pack, String cc, String slug) {
  final o = pack.overrides[cc];
  final label = slug
      .replaceFirst(RegExp(r'^[a-z]{2}_'), '')
      .replaceFirst(RegExp(r'_line$'), '')
      .replaceAll('_', ' ');
  return SignatureRecipe(
    id: '${pack.id}$emblemIdSep$slug',
    title: '${pack.title} · ${label[0].toUpperCase()}${label.substring(1)}',
    version: pack.version,
    status: pack.status,
    approvedAt: pack.approvedAt,
    notes: pack.notes,
    base: pack.base,
    envelope: pack.envelope,
    overrides: {
      ...pack.overrides,
      cc: CountryOverride(
        params: {...?o?.params, 'clip.code': slug},
        reason: o?.reason ?? 'Emblem option',
      ),
    },
    heroes: pack.heroes,
    locks: const {},
    tokens: pack.tokens,
    layout: pack.layout,
    countries: pack.countries,
    samplePairs: pack.samplePairs,
  );
}

/// Separator between a pack id and an emblem slug in an emblem tee's id.
const String emblemIdSep = '__';
