import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:design_forge/design_forge.dart'
    show SignaturePackCodec, SignatureRecipe;
import 'package:design_studio/design_studio.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// Remote Signature packs (M243): new tee designs without an app update.
///
/// The packs (`index.json` + `<id>.pack.json`, the same files the Lab writes
/// to `packages/design_studio/assets/signature/`) are published to Firebase
/// Storage under [remotePrefix] by `scripts/publish-signature-packs.sh`. The
/// app keeps the last good download in its support directory and uses it in
/// place of the bundled packs; with no download yet (first launch offline,
/// tests) it uses the bundled packs, so designs never disappear.
///
/// A download is only kept once the whole catalog decodes, so a broken or
/// half-published upload can never replace working designs. The remote index
/// is the source of truth: it can add, remove, reorder or approve designs.
/// A remote pack can only use engine features and art this build already
/// has; one that cannot resolve for a country is simply not offered there.
class SignaturePackStore {
  SignaturePackStore({
    required this.fetch,
    required this.cacheRoot,
    Future<String> Function(String key)? bundled,
    this.includeDrafts,
  }) : bundled = bundled ?? rootBundle.loadString;

  /// The Storage folder the packs are published to.
  static const String remotePrefix = 'signature/';

  /// The newest remote index `schema` this build understands. The publish
  /// script stamps `schema`; a bigger one means "needs a newer app" and the
  /// download is ignored.
  static const int supportedSchema = 1;

  /// The engine level this build draws (M244: 2 = Flag Grid; M245: 3 =
  /// service-ribbon cells; M251: 4 = group passport `{{passportTrips}}`;
  /// M312/M315: 5 = clip detail layer, Flag Emblem / Flag Map).
  /// The publish script lists, under the index's
  /// `needs`, each pack that needs more than level 1; a pack needing more
  /// than this build has is skipped, so older apps keep getting every other
  /// design instead of rejecting the update.
  static const int engineLevel = 5;

  /// The raw remote index of the last download (change detection); the
  /// cache's `index.json` lists only the packs this build kept.
  static const String _remoteIndexFile = 'remote_index.json';

  static const String _cacheDirName = 'signature_packs';

  /// Reads one remote file by name (`index.json`, `torn_flag.pack.json`).
  /// Null or a throw counts as unavailable.
  final Future<String?> Function(String name) fetch;

  /// Where the cache folder lives (the app support directory).
  final Future<Directory> Function() cacheRoot;

  /// Reads a bundled asset.
  final Future<String> Function(String key) bundled;

  /// Overrides [SignatureCatalog.load]'s draft rule (tests).
  final bool? includeDrafts;

  Future<Directory> _cacheDir() async =>
      Directory('${(await cacheRoot()).path}/$_cacheDirName');

  /// The designs to show: the last good download, else the bundled packs.
  Future<SignatureCatalog> load() async {
    try {
      final cached = await _loadCached();
      if (cached != null) return cached;
    } catch (_) {
      // A cache that no longer decodes (e.g. written by another build) is
      // ignored; the next refresh replaces it.
    }
    return _load(bundled, SignatureCatalog.bundlePrefix);
  }

  Future<SignatureCatalog?> _loadCached() async {
    final dir = await _cacheDir();
    final index = File('${dir.path}/${SignatureCatalog.indexFile}');
    if (!await index.exists()) return null;
    return _load((p) => File(p).readAsString(), '${dir.path}/');
  }

  Future<SignatureCatalog> _load(
    Future<String> Function(String) loader,
    String prefix,
  ) =>
      includeDrafts == null
          ? SignatureCatalog.load(loader, prefix: prefix)
          : SignatureCatalog.load(
            loader,
            prefix: prefix,
            includeDrafts: includeDrafts!,
          );

  /// Checks Storage for new designs and keeps them when they are valid.
  ///
  /// Only the small index is downloaded when nothing changed (the publish
  /// script stamps a content hash `rev` into it, so any pack edit changes
  /// the index too).
  Future<PackRefreshResult> refresh() async {
    try {
      final indexRaw = await fetch(SignatureCatalog.indexFile);
      if (indexRaw == null) return PackRefreshResult.failed;
      final index = jsonDecode(indexRaw);
      if (index is! Map || index['packs'] is! List) {
        return PackRefreshResult.failed;
      }
      final schema = index['schema'];
      if (schema is int && schema > supportedSchema) {
        return PackRefreshResult.needsNewerApp;
      }

      final dir = await _cacheDir();
      final cachedIndex = File('${dir.path}/$_remoteIndexFile');
      if (await cachedIndex.exists() &&
          await cachedIndex.readAsString() == indexRaw) {
        return PackRefreshResult.upToDate;
      }

      final needs = index['needs'];
      final ids = [
        for (final id in (index['packs'] as List).cast<String>())
          if (needs is! Map || (needs[id] as num? ?? 1) <= engineLevel) id,
      ];
      final files = <String, String>{
        SignatureCatalog.indexFile: jsonEncode({...index, 'packs': ids}),
        _remoteIndexFile: indexRaw,
      };
      final bodies = await Future.wait([
        for (final id in ids) fetch(SignatureCatalog.packFile(id)),
      ]);
      for (var i = 0; i < ids.length; i++) {
        final body = bodies[i];
        if (body == null) return PackRefreshResult.failed;
        files[SignatureCatalog.packFile(ids[i])] = body;
      }

      // Every pack must decode before anything is kept.
      final fresh = await SignatureCatalog.load(
        (p) async => files[p] ?? (throw FormatException('missing $p')),
        prefix: '',
        includeDrafts: true,
      );

      final before = await _everyPack();
      await _replaceCache(dir, files);
      final after = {for (final p in fresh.packs) p.id: _encode(p)};
      if (_sameMap(before, after)) return PackRefreshResult.upToDate;
      return after.keys.any((id) => !before.containsKey(id))
          ? PackRefreshResult.newDesigns
          : PackRefreshResult.updated;
    } catch (e) {
      // Offline is routine; a rejected upload (bad pack) is worth seeing.
      debugPrint('[signature-packs] refresh failed: $e');
      return PackRefreshResult.failed;
    }
  }

  static String _encode(SignatureRecipe p) => SignaturePackCodec.encode(p);

  static bool _sameMap(Map<String, String> a, Map<String, String> b) =>
      a.length == b.length &&
      a.keys.toList().join(',') == b.keys.toList().join(',') &&
      a.entries.every((e) => b[e.key] == e.value);

  /// Every pack currently shown, drafts included, id → encoding.
  Future<Map<String, String>> _everyPack() async {
    Future<SignatureCatalog> all(Future<String> Function(String) l, String p) =>
        SignatureCatalog.load(l, prefix: p, includeDrafts: true);
    try {
      final dir = await _cacheDir();
      final SignatureCatalog c;
      if (await File('${dir.path}/${SignatureCatalog.indexFile}').exists()) {
        c = await all((p) => File(p).readAsString(), '${dir.path}/');
      } else {
        c = await all(bundled, SignatureCatalog.bundlePrefix);
      }
      return {for (final p in c.packs) p.id: _encode(p)};
    } catch (_) {
      return const {};
    }
  }

  /// Writes [files] to a fresh folder and swaps it in, so a reader never
  /// sees half an update.
  Future<void> _replaceCache(Directory dir, Map<String, String> files) async {
    final tmp = Directory('${dir.path}.tmp');
    if (await tmp.exists()) await tmp.delete(recursive: true);
    await tmp.create(recursive: true);
    for (final e in files.entries) {
      await File('${tmp.path}/${e.key}').writeAsString(e.value, flush: true);
    }
    final old = Directory('${dir.path}.old');
    if (await old.exists()) await old.delete(recursive: true);
    if (await dir.exists()) await dir.rename(old.path);
    await tmp.rename(dir.path);
    if (await old.exists()) await old.delete(recursive: true);
  }

  /// Forgets the download so the bundled packs show again (tests, support).
  @visibleForTesting
  Future<void> clearCache() async {
    final dir = await _cacheDir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

/// What a refresh found.
enum PackRefreshResult {
  /// New designs were added.
  newDesigns,

  /// Existing designs changed (tuned, reordered, approved or removed).
  updated,

  /// Nothing changed since the last download.
  upToDate,

  /// The published packs need a newer app; the current ones stay.
  needsNewerApp,

  /// Offline, not published yet, or a broken upload; the current ones stay.
  failed;

  /// Whether the designs on screen should reload.
  bool get changed => this == newDesigns || this == updated;

  /// A short line for the refresh button's snack bar.
  String get message => switch (this) {
    newDesigns => 'New designs added',
    updated => 'Designs updated',
    upToDate => 'You have the latest designs',
    needsNewerApp => 'Update Roavvy to get the newest designs',
    failed => "Couldn't check for new designs",
  };
}

/// Reads a published pack file from the default Storage bucket.
Future<String?> storagePackFetch(String name) async {
  final data = await FirebaseStorage.instance
      .ref('${SignaturePackStore.remotePrefix}$name')
      .getData(512 * 1024)
      .timeout(const Duration(seconds: 15));
  return data == null ? null : utf8.decode(data);
}

/// The production store: Storage + the app support directory.
/// Loads drafts too: [signaturePacksProvider] decides who sees them (M247).
SignaturePackStore defaultSignaturePackStore() => SignaturePackStore(
  fetch: storagePackFetch,
  cacheRoot: getApplicationSupportDirectory,
  includeDrafts: true,
);
