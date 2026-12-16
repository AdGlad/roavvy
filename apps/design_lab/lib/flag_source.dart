import 'dart:convert';
import 'dart:io';

import 'package:design_forge_render/design_forge_render.dart';

/// Locates the Roavvy flag SVGs on disk (this is a dev tool, so it reads the
/// repo assets directly rather than bundling 271 files). Tries to auto-discover
/// the repo from the current directory / executable path, with a sensible
/// fallback; the path is user-overridable in the UI.
class FlagSource {
  FlagSource(this.dir);

  final Directory dir;

  static const _relFromRepo = 'apps/mobile_flutter/assets/flags/svg';

  /// Sibling silhouettes directory (`…/assets/silhouettes`).
  Directory get silhouetteDir =>
      Directory('${dir.parent.parent.path}/silhouettes');

  /// Discover the flags directory, or null if not found.
  static FlagSource? locate() {
    final candidates = <String>[];
    // Walk up from cwd and from the executable location.
    for (final start in [Directory.current.path, Platform.resolvedExecutable]) {
      var d = Directory(start);
      for (var i = 0; i < 12; i++) {
        candidates.add('${d.path}/$_relFromRepo');
        final parent = d.parent;
        if (parent.path == d.path) break;
        d = parent;
      }
    }
    // Last-resort absolute default (this machine's checkout).
    candidates.add('/Users/adglad/git/roavvy/$_relFromRepo');

    for (final c in candidates) {
      final dir = Directory(c);
      if (dir.existsSync() && File('${dir.path}/us.svg').existsSync()) {
        return FlagSource(dir);
      }
    }
    return null;
  }

  /// All available ISO-2 flag codes, sorted.
  List<String> codes() {
    final out = <String>[];
    for (final f in dir.listSync()) {
      final name = f.path.split(Platform.pathSeparator).last;
      if (name.endsWith('.svg')) out.add(name.substring(0, name.length - 4));
    }
    out.sort();
    return out;
  }

  /// Repo root (…/apps/mobile_flutter/assets/flags/svg → up 5).
  Directory get _repoRoot {
    var d = dir;
    for (var i = 0; i < 5; i++) {
      d = d.parent;
    }
    return d;
  }

  /// Silhouette source dirs by kind. The `silhouette_factory` tool holds the full
  /// per-kind sets as potrace SVGs (animals in `svg/`, plus `svg_plants/` and
  /// `svg_landmarks/`), organised in per-country subfolders. The app currently
  /// bundles only a curated one-per-country animal subset, so for the dev Lab we
  /// read the factory sets (falling back to the bundled dir for animals).
  Map<String, Directory> get _silhouetteDirs {
    final factory = '${_repoRoot.path}/tools/silhouette_factory/assets';
    final factoryAnimals = Directory('$factory/svg');
    return {
      'animal': factoryAnimals.existsSync() ? factoryAnimals : silhouetteDir,
      'plant': Directory('$factory/svg_plants'),
      'landmark': Directory('$factory/svg_landmarks'),
    };
  }

  // slug → absolute .svg path, and slug → kind. Built once, lazily.
  Map<String, String>? _index;
  final Map<String, String> _kind = {};

  /// The aligned emblem set (owner, 2026-12-16): every national-symbol
  /// silhouette from every copy on the machine, one SVG per emblem, built by
  /// `scripts/build_emblem_set.py` (`tools/emblems/assets/<CC>/<slug>.svg`,
  /// `tools/emblems/index.json`).
  Directory get emblemDir =>
      Directory('${_repoRoot.path}/tools/emblems/assets');

  Map<String, List<Map<String, dynamic>>> _emblemIndex() {
    final f = File('${_repoRoot.path}/tools/emblems/index.json');
    if (!f.existsSync()) return const {};
    final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    return {
      for (final e in j.entries)
        e.key: [
          for (final x in e.value as List) (x as Map).cast<String, dynamic>(),
        ],
    };
  }

  /// Line-art symbols (M311, ADR-194): `tools/symbol_lineart/assets/svg/<CC>/`
  /// holds `<slug>.svg` (the fill mask) and `<slug>.detail.svg` (the
  /// interior lines). Their kind comes from `symbols.json`.
  Directory get lineArtDir =>
      Directory('${_repoRoot.path}/tools/symbol_lineart/assets/svg');

  Map<String, String> _lineArtKinds() {
    final f = File('${_repoRoot.path}/tools/symbol_lineart/symbols.json');
    if (!f.existsSync()) return const {};
    final out = <String, String>{};
    final table = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    table.forEach((cc, v) {
      if (cc.startsWith('_') || v is! List) return;
      for (final s in v) {
        final m = s as Map<String, dynamic>;
        final kind = m['kind'] as String? ?? 'landmark';
        out[m['slug'] as String] = kind == 'nature' ? 'landmark' : kind;
      }
    });
    return out;
  }

  /// Line-art symbol slugs for [countryCode] (upper or lower case), in the
  /// order `symbols.json` lists them.
  List<String> lineArtSlugsFor(String countryCode) {
    final d = Directory('${lineArtDir.path}/${countryCode.toUpperCase()}');
    if (!d.existsSync()) return const [];
    final have = {
      for (final f in d.listSync())
        if (f.path.endsWith('.svg') && !f.path.endsWith('.detail.svg'))
          f.path.split(Platform.pathSeparator).last.replaceAll('.svg', ''),
    };
    final order = _lineArtKinds().keys.where(have.contains).toList();
    return [...order, ...have.difference(order.toSet())];
  }

  /// Every symbol [countryCode] has (M314): its line-art symbols first
  /// (interior detail), then its animal, landmark and plant silhouettes
  /// from the silhouette factory (outline only).
  List<String> symbolsFor(String countryCode) {
    final cc = countryCode.toUpperCase();
    final out = [...lineArtSlugsFor(cc)];
    final emblems = _emblemIndex()[cc];
    if (emblems != null) {
      for (final m in emblems) {
        final slug = m['slug'] as String;
        if (!out.contains(slug)) out.add(slug);
      }
      return out;
    }
    for (final d in _silhouetteDirs.values) {
      final dir = Directory('${d.path}/$cc');
      if (!dir.existsSync()) continue;
      final names = [
        for (final f in dir.listSync())
          if (f.path.endsWith('.svg'))
            f.path.split(Platform.pathSeparator).last.replaceAll('.svg', ''),
      ]..sort();
      for (final n in names) {
        if (!out.contains(n)) out.add(n);
      }
    }
    return out;
  }

  /// 'animal' / 'landmark' / 'plant' for a symbol slug.
  String? symbolKind(String slug) {
    _ensureIndex();
    return _kind[slug];
  }

  void _ensureIndex() {
    if (_index != null) return;
    final idx = <String, String>{};
    // The app's bundled silhouettes next (owner, 2026-12-16): they are the
    // detailed versions, with interior lines cut in (the eagle's head, the
    // Eiffel lattice), where the factory copies of the same slugs are plain
    // shapes. Line art is indexed first below, so it still wins.
    final appKinds = <String, String>{};
    if (silhouetteDir.existsSync()) {
      for (final f in silhouetteDir.listSync()) {
        if (f is! File || !f.path.endsWith('.svg')) continue;
        final slug = f.path
            .split(Platform.pathSeparator)
            .last
            .replaceAll('.svg', '');
        appKinds[slug] = f.path;
      }
    }
    // Line art first, so a line-art slug wins over a silhouette of the same
    // name.
    final kinds = _lineArtKinds();
    if (lineArtDir.existsSync()) {
      for (final f in lineArtDir.listSync(recursive: true)) {
        if (f is! File) continue;
        final name = f.path.split(Platform.pathSeparator).last;
        if (!name.endsWith('.svg') || name.endsWith('.detail.svg')) continue;
        final slug = name.substring(0, name.length - 4);
        idx[slug] = f.path;
        _kind[slug] = kinds[slug] ?? 'landmark';
      }
    }
    // The aligned emblem set next: the best copy of every emblem.
    for (final e in _emblemIndex().entries) {
      for (final m in e.value) {
        final slug = m['slug'] as String;
        final path = '${emblemDir.path}/${e.key}/$slug.svg';
        if (!File(path).existsSync()) continue;
        idx.putIfAbsent(slug, () => path);
        _kind.putIfAbsent(slug, () => m['kind'] as String? ?? 'animal');
      }
    }
    appKinds.forEach((slug, path) {
      idx.putIfAbsent(slug, () => path);
    });
    _silhouetteDirs.forEach((kind, d) {
      if (!d.existsSync()) return;
      for (final f in d.listSync(recursive: true)) {
        if (f is! File) continue;
        final name = f.path.split(Platform.pathSeparator).last;
        if (!name.endsWith('.svg')) continue;
        final slug = name.substring(0, name.length - 4);
        idx.putIfAbsent(slug, () => f.path);
        _kind.putIfAbsent(slug, () => kind);
      }
    });
    _index = idx;
  }

  /// All available silhouette slugs (across animal/plant/landmark), sorted.
  List<String> silhouetteSlugs() {
    _ensureIndex();
    return _index!.keys.toList()..sort();
  }

  /// Silhouette slugs grouped by kind ('animal' / 'plant' / 'landmark'), read
  /// straight from the per-kind source dirs (accurate — no slug guessing).
  Map<String, List<String>> silhouettesByKind() {
    _ensureIndex();
    final result = <String, List<String>>{
      'animal': [],
      'plant': [],
      'landmark': [],
    };
    _kind.forEach((slug, kind) => (result[kind] ??= []).add(slug));
    for (final v in result.values) {
      v.sort();
    }
    return result;
  }

  /// Absolute path to a silhouette SVG by slug, or null.
  String? silhouettePath(String slug) {
    _ensureIndex();
    // `<slug>.detail` = a line-art symbol's interior lines, beside its mask.
    if (slug.endsWith('.detail')) {
      final base = _index![slug.substring(0, slug.length - 7)];
      return base?.replaceFirst(RegExp(r'\.svg$'), '.detail.svg');
    }
    return _index![slug];
  }

  // ISO-2 (lowercase) → English country name, parsed once from the app's
  // canonical map so the Lab has a single source of truth (never duplicated).
  Map<String, String>? _names;

  /// Country display names by lowercase ISO-2 code (e.g. `sc` → `Seychelles`).
  /// Read from `apps/mobile_flutter/lib/core/country_names.dart`; empty if that
  /// file is missing. Values may be single- or double-quoted in the source.
  Map<String, String> countryNames() {
    if (_names != null) return _names!;
    final out = <String, String>{};
    final f = File(
      '${_repoRoot.path}/apps/mobile_flutter/lib/core/country_names.dart',
    );
    if (f.existsSync()) {
      final re = RegExp("'([A-Z]{2})':\\s*(['\"])(.*?)\\2");
      for (final m in re.allMatches(f.readAsStringSync())) {
        out[m.group(1)!.toLowerCase()] = m.group(3)!;
      }
    }
    _names = out;
    return out;
  }

  Directory get _assetsDir => dir.parent.parent;
  Directory get countryPathsDir =>
      Directory('${_assetsDir.path}/country_paths');

  /// Whether [code] has a country outline (M314).
  bool hasCountryOutline(String code) =>
      File('${countryPathsDir.path}/${code.toLowerCase()}.json').existsSync();

  /// State / province borders and rivers per country (M313), same frame as
  /// [countryPathsDir].
  Directory get countryDetailDir =>
      Directory('${_assetsDir.path}/country_detail');

  /// Real passport entry/exit stamp PNGs (ink on transparent) live in the app's
  /// `assets/mobile_png/`, indexed by `assets/mobile_meta/stamp_manifest.json`.
  Directory get _stampDir => Directory('${_assetsDir.path}/mobile_png');

  // Normalised slug (`sc_entry`, `us_exit`) → absolute PNG path. Normalising to
  // the `cc_<name>` convention lets the same single-country filtering used for
  // silhouettes work unchanged. Built once, lazily.
  Map<String, String>? _stampIndex;
  final Map<String, String> _stampMeta = {};

  // M263: read from the app's own manifest, never from file names. Some files
  // hold another country's stamp (`south-africa-za-entry.png` is a US one) and
  // are unlinked in the manifest; the Lab must show what the app prints.
  void _ensureStampIndex() {
    if (_stampIndex != null) return;
    final idx = <String, String>{};
    final metaDir = '${_assetsDir.path}/mobile_meta';
    final manifest = File('$metaDir/stamp_manifest.json');
    if (manifest.existsSync()) {
      final map = (jsonDecode(manifest.readAsStringSync()) as Map)
          .cast<String, String>();
      final re = RegExp(r'^([A-Z]{2})-(entry|exit)$');
      for (final MapEntry(:key, value: base) in map.entries) {
        final m = re.firstMatch(key);
        if (m == null) continue;
        final meta = File('$metaDir/$base.json');
        if (!meta.existsSync()) continue;
        final png = (jsonDecode(meta.readAsStringSync()) as Map)['png_asset'];
        final slug = '${m.group(1)!.toLowerCase()}_${m.group(2)}';
        idx[slug] = '${_stampDir.path}/$png';
        _stampMeta[slug] = meta.path;
      }
    }
    _stampIndex = idx;
  }

  /// Normalised passport-stamp slugs (`sc_entry`, `sc_exit`, …), sorted.
  List<String> passportStampSlugs() {
    _ensureStampIndex();
    return _stampIndex!.keys.toList()..sort();
  }

  /// Absolute path to a passport-stamp PNG by slug, or null.
  String? passportStampPath(String slug) {
    _ensureStampIndex();
    return _stampIndex![slug];
  }

  /// Absolute path to a passport-stamp's JSON metadata (date position/font),
  /// or null.
  String? passportStampMetaPath(String slug) {
    _ensureStampIndex();
    return _stampMeta[slug];
  }

  Directory get continentPathsDir =>
      Directory('${_assetsDir.path}/continent_paths');

  // Lowercase ISO-2 → continent id, parsed from `<continent>_countries.json`.
  Map<String, String>? _continentOf;

  /// Country → continent map (for the Stats template's continent count).
  Map<String, String> continentOfCountry() {
    if (_continentOf != null) return _continentOf!;
    final out = <String, String>{};
    final d = continentPathsDir;
    if (d.existsSync()) {
      const suffix = '_countries.json';
      for (final f in d.listSync()) {
        if (f is! File) continue;
        final name = f.path.split(Platform.pathSeparator).last;
        if (!name.endsWith(suffix)) continue;
        final continent = name.substring(0, name.length - suffix.length);
        try {
          final j = jsonDecode(f.readAsStringSync()) as Map;
          final countries = (j['countries'] as Map?) ?? const {};
          for (final k in countries.keys) {
            out[(k as String).toLowerCase()] = continent;
          }
        } catch (_) {
          /* skip malformed */
        }
      }
    }
    _continentOf = out;
    return out;
  }

  /// Continent outline ids available (e.g. 'europe', 'asia'), excluding the
  /// per-country variants.
  List<String> continents() {
    final d = continentPathsDir;
    if (!d.existsSync()) return const [];
    final out = <String>[];
    for (final f in d.listSync()) {
      final name = f.path.split(Platform.pathSeparator).last;
      if (name.endsWith('.json') && !name.endsWith('_countries.json')) {
        out.add(name.substring(0, name.length - 5));
      }
    }
    out.sort();
    return out;
  }

  SvgFlagResolver resolver() => SvgFlagResolver(
    (code) => File('${dir.path}/$code.svg').readAsString(),
    silhouetteLookup: (slug) {
      final path = silhouettePath(slug) ?? '${silhouetteDir.path}/$slug.svg';
      return File(path).readAsString();
    },
    countryOutlineLookup: (code) =>
        File('${countryPathsDir.path}/$code.json').readAsString(),
    countryDetailLookup: (code) =>
        File('${countryDetailDir.path}/$code.json').readAsString(),
    continentOutlineLookup: (name) =>
        File('${continentPathsDir.path}/$name.json').readAsString(),
    passportStampLookup: (slug) {
      final path = passportStampPath(slug);
      if (path == null) throw StateError('no passport stamp for $slug');
      return File(path).readAsBytes();
    },
    passportMetaLookup: (slug) {
      final path = passportStampMetaPath(slug);
      if (path == null) throw StateError('no passport meta for $slug');
      return File(path).readAsString();
    },
  );

  /// `<repo>/design_studio/generated_batches/lab_export`, created on demand.
  Directory get labOutputDir {
    // dir = <repo>/apps/mobile_flutter/assets/flags/svg → up 5 to <repo>.
    var repo = dir;
    for (var i = 0; i < 5; i++) {
      repo = repo.parent;
    }
    final out = Directory(
      '${repo.path}/design_studio/generated_batches/lab_export',
    );
    out.createSync(recursive: true);
    return out;
  }
}
