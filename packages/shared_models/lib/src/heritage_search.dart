import 'dart:convert';

import 'world_heritage_site.dart';

// M372 / ADR-200: fair guessing for the Heritage Daily. Accent- and
// typo-tolerant search over official names plus an alias table, and the
// right-country check. Matching a guess still uses site ids: a search hit
// carries its site, so picking an alias picks that site's id.

// ── Normalisation ─────────────────────────────────────────────────────────────

final RegExp _htmlTag = RegExp(r'<[^>]*>');

/// Removes HTML tags left in UNESCO names ("Ulu<U>r</U>u" → "Uluru",
/// "Fujian <em>Tulou</em>" → "Fujian Tulou").
String stripHtmlTags(String s) =>
    s.replaceAll(_htmlTag, '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Normalises a name or query for search: HTML tags stripped, lowercase,
/// accents folded (a wider table than the M371 guess normaliser, e.g.
/// "Ħal" → "hal", "Jāmé" → "jame", "Þingvellir" → "thingvellir"), every
/// non-alphanumeric character turned into a space, spaces collapsed.
///
/// Unlike the guess normaliser, bracketed text is kept: "Pont du Gard (Roman
/// Aqueduct)" is also found by "aqueduct".
String normalizeForSearch(String s) {
  final lower = stripHtmlTags(s).toLowerCase();
  final b = StringBuffer();
  for (final rune in lower.runes) {
    if ((rune >= 0x61 && rune <= 0x7A) || (rune >= 0x30 && rune <= 0x39)) {
      b.writeCharCode(rune);
    } else if (rune == 0x27 || rune == 0x2019 || rune == 0x2BC) {
      // Apostrophes join: "Giant's" → "giants", "Sana'a" → "sanaa".
    } else {
      final folded = kSearchDiacritics[rune];
      b.write(folded ?? ' ');
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Latin letters with accents (lowercase; input is lowercased first) mapped
/// to their plain letters.
const Map<int, String> kSearchDiacritics = {
  0xE0: 'a', 0xE1: 'a', 0xE2: 'a', 0xE3: 'a', 0xE4: 'a', 0xE5: 'a', //
  0x101: 'a', 0x103: 'a', 0x105: 'a', 0x1CE: 'a',
  0xE6: 'ae', 0xE7: 'c', 0x107: 'c', 0x109: 'c', 0x10B: 'c', 0x10D: 'c',
  0x10F: 'd', 0x111: 'd', 0xF0: 'd', 0x1E0D: 'd',
  0xE8: 'e', 0xE9: 'e', 0xEA: 'e', 0xEB: 'e', 0x113: 'e', 0x115: 'e',
  0x117: 'e', 0x119: 'e', 0x11B: 'e', 0x1EBF: 'e', 0x1EC7: 'e',
  0x11D: 'g', 0x11F: 'g', 0x121: 'g', 0x123: 'g',
  0x125: 'h', 0x127: 'h', 0x1E25: 'h',
  0xEC: 'i', 0xED: 'i', 0xEE: 'i', 0xEF: 'i', 0x129: 'i', 0x12B: 'i',
  0x12D: 'i', 0x12F: 'i', 0x131: 'i', 0x1D0: 'i',
  0x135: 'j', 0x137: 'k',
  0x13A: 'l', 0x13C: 'l', 0x13E: 'l', 0x140: 'l', 0x142: 'l',
  0xF1: 'n', 0x144: 'n', 0x146: 'n', 0x148: 'n', 0x1E47: 'n',
  0xF2: 'o', 0xF3: 'o', 0xF4: 'o', 0xF5: 'o', 0xF6: 'o', 0xF8: 'o',
  0x14D: 'o', 0x14F: 'o', 0x151: 'o', 0x1A1: 'o', 0x1D2: 'o', 0x153: 'oe',
  0x155: 'r', 0x157: 'r', 0x159: 'r', 0x1E5B: 'r',
  0x15B: 's', 0x15D: 's', 0x15F: 's', 0x161: 's', 0x219: 's', 0x1E63: 's',
  0xDF: 'ss',
  0x163: 't', 0x165: 't', 0x167: 't', 0x21B: 't', 0x1E6D: 't', 0xFE: 'th',
  0xF9: 'u', 0xFA: 'u', 0xFB: 'u', 0xFC: 'u', 0x169: 'u', 0x16B: 'u',
  0x16D: 'u', 0x16F: 'u', 0x171: 'u', 0x173: 'u', 0x1B0: 'u', 0x1D4: 'u',
  0x175: 'w', 0xFD: 'y', 0xFF: 'y', 0x177: 'y',
  0x17A: 'z', 0x17C: 'z', 0x17E: 'z',
};

// ── Edit distance ─────────────────────────────────────────────────────────────

/// Optimal-string-alignment distance (insert, delete, substitute, swap two
/// neighbours), stopping early once it must exceed [max].
int boundedEditDistance(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  if (a == b) return 0;
  final n = a.length, m = b.length;
  var prev2 = List<int>.filled(m + 1, 0);
  var prev = List<int>.generate(m + 1, (j) => j);
  var cur = List<int>.filled(m + 1, 0);
  for (var i = 1; i <= n; i++) {
    cur[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= m; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = prev[j] + 1;
      if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
      if (prev[j - 1] + cost < v) v = prev[j - 1] + cost;
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1) &&
          prev2[j - 2] + 1 < v) {
        v = prev2[j - 2] + 1;
      }
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    final t = prev2;
    prev2 = prev;
    prev = cur;
    cur = t;
  }
  return prev[m];
}

/// Typos allowed in a query token of this length: none under 4 letters, one
/// up to 7, two from 8.
int typoAllowance(int length) => length < 4 ? 0 : (length < 8 ? 1 : 2);

/// Whether query token [q] matches name token [t]: [t] starts with [q], or
/// [q] is within [typoAllowance] of [t] or of a prefix of [t] (the user is
/// still typing).
bool fuzzyTokenMatch(String q, String t) {
  if (t.startsWith(q)) return true;
  final max = typoAllowance(q.length);
  if (max == 0) return false;
  if (boundedEditDistance(q, t, max) <= max) return true;
  for (var len = q.length - max; len <= q.length + max; len++) {
    if (len < 3 || len >= t.length) continue;
    if (boundedEditDistance(q, t.substring(0, len), max) <= max) return true;
  }
  return false;
}

// ── Alias table ───────────────────────────────────────────────────────────────

/// Parses alias data into `siteId → aliases`.
///
/// Accepts, and merges, every shape the data may take:
/// - [aliasesJson]: the bundled `whs_aliases.json`, either
///   `{"aliases": {"274": ["Machu Picchu"]}}` or the bare map;
/// - [sitesJson]: `whs_sites.json`, whose entries may carry an `aliases` list
///   (M376 may add it, possibly empty) or no such field at all.
/// Bad entries are skipped; duplicates (ignoring case/accents) are dropped.
Map<String, List<String>> parseWhsAliases({
  String? aliasesJson,
  String? sitesJson,
}) {
  final out = <String, List<String>>{};
  final seen = <String, Set<String>>{};
  void add(String id, Object? names) {
    if (names is! List) return;
    for (final n in names) {
      if (n is! String) continue;
      final clean = stripHtmlTags(n);
      final key = normalizeForSearch(clean);
      if (key.isEmpty) continue;
      if ((seen[id] ??= <String>{}).add(key)) {
        (out[id] ??= <String>[]).add(clean);
      }
    }
  }

  if (sitesJson != null && sitesJson.isNotEmpty) {
    try {
      final list = jsonDecode(sitesJson);
      if (list is List) {
        for (final e in list) {
          if (e is Map && e['siteId'] is String) {
            add(e['siteId'] as String, e['aliases']);
          }
        }
      }
    } catch (_) {}
  }
  if (aliasesJson != null && aliasesJson.isNotEmpty) {
    try {
      final decoded = jsonDecode(aliasesJson);
      final map = decoded is Map && decoded['aliases'] is Map
          ? decoded['aliases'] as Map
          : decoded;
      if (map is Map) {
        map.forEach((k, v) {
          if (k is String) add(k, v);
        });
      }
    } catch (_) {}
  }
  return out;
}

// ── Search ────────────────────────────────────────────────────────────────────

/// One search result: a site and, when it was found by an alias rather than
/// its official name, that alias.
class HeritageSearchHit {
  const HeritageSearchHit(this.site, {this.alias});

  final WorldHeritageSite site;

  /// The alias that matched ("Machu Picchu"), or null for a name match.
  final String? alias;

  /// "Machu Picchu · Historic Sanctuary of Machu Picchu" for an alias hit,
  /// else the official name (HTML tags removed).
  String get label {
    final name = stripHtmlTags(site.name);
    return alias == null ? name : '$alias · $name';
  }
}

class _Entry {
  _Entry(this.site, this.text, this.alias)
      : norm = normalizeForSearch(text),
        tokens = normalizeForSearch(text).split(' ');

  final WorldHeritageSite site;
  final String text;
  final String? alias;
  final String norm;
  final List<String> tokens;
}

/// Accent- and typo-tolerant search over official names and aliases.
///
/// Ranking (best first):
/// 0. the name starts with the query ("petra" → Petra);
/// 1. a word in the name starts with the query;
/// 2. the name contains the query;
/// 3. every query word matches a word in the name, allowing small typos.
/// Within a rank, official names beat aliases, then shorter names win.
/// One hit per site id (transboundary sites appear once).
class HeritageSearchIndex {
  HeritageSearchIndex(
    List<WorldHeritageSite> sites, {
    Map<String, List<String>> aliases = const {},
  }) {
    final seenIds = <String>{};
    for (final s in sites) {
      if (!seenIds.add(s.siteId)) continue;
      _entries.add(_Entry(s, stripHtmlTags(s.name), null));
      for (final a in aliases[s.siteId] ?? const <String>[]) {
        _entries.add(_Entry(s, a, a));
      }
    }
  }

  final List<_Entry> _entries = [];

  static int? _rank(_Entry e, String q, List<String> qTokens) {
    if (e.norm.startsWith(q)) return 0;
    if (e.tokens.any((t) => t.startsWith(q))) return 1;
    if (e.norm.contains(q)) return 2;
    if (qTokens.every((qt) => e.tokens.any((t) => fuzzyTokenMatch(qt, t)))) {
      return 3;
    }
    return null;
  }

  /// Up to [limit] hits for [query]; empty under 2 characters. [where]
  /// narrows the sites (e.g. a region filter).
  List<HeritageSearchHit> search(
    String query, {
    int limit = 8,
    bool Function(WorldHeritageSite site)? where,
  }) {
    final q = normalizeForSearch(query);
    if (q.length < 2) return const [];
    final qTokens = q.split(' ');
    final best = <String, ({int rank, _Entry entry})>{};
    for (final e in _entries) {
      if (where != null && !where(e.site)) continue;
      final r = _rank(e, q, qTokens);
      if (r == null) continue;
      final prior = best[e.site.siteId];
      if (prior == null || _better(r, e, prior.rank, prior.entry)) {
        best[e.site.siteId] = (rank: r, entry: e);
      }
    }
    final ranked = best.values.toList()
      ..sort((a, b) {
        if (a.rank != b.rank) return a.rank.compareTo(b.rank);
        final aa = a.entry.alias == null ? 0 : 1;
        final ba = b.entry.alias == null ? 0 : 1;
        if (aa != ba) return aa.compareTo(ba);
        final l = a.entry.norm.length.compareTo(b.entry.norm.length);
        if (l != 0) return l;
        return a.entry.norm.compareTo(b.entry.norm);
      });
    return [
      for (final r in ranked.take(limit))
        HeritageSearchHit(r.entry.site, alias: r.entry.alias),
    ];
  }

  static bool _better(int r, _Entry e, int pr, _Entry pe) {
    if (r != pr) return r < pr;
    // Same rank. When the official name starts with the query it wins
    // ("taj" → "Taj Mahal", not "Taj · Taj Mahal"); otherwise the closer
    // (shorter) text wins, so "machu pichu" shows the "Machu Picchu" alias.
    if (r == 0 && (e.alias == null) != (pe.alias == null)) {
      return e.alias == null;
    }
    return e.norm.length < pe.norm.length;
  }
}

// ── Right country ─────────────────────────────────────────────────────────────

/// Whether a wrong guess is in the answer's country (ADR-200 §2): a different
/// site sharing at least one country with the answer (transboundary sites
/// list every country they cover). Never true for the answer itself.
bool isRightCountryGuess({
  required String guessSiteId,
  required Iterable<String> guessCountryCodes,
  required String answerSiteId,
  required Iterable<String> answerCountryCodes,
}) {
  if (guessSiteId == answerSiteId) return false;
  final answer = answerCountryCodes.map((c) => c.toUpperCase()).toSet();
  return guessCountryCodes.any((c) => answer.contains(c.toUpperCase()));
}

/// Country codes of every record of [siteId] in [sites] (a transboundary site
/// has one record per country).
Set<String> countryCodesOfSite(
        String siteId, Iterable<WorldHeritageSite> sites) =>
    {
      for (final s in sites)
        if (s.siteId == siteId) s.countryCode.toUpperCase(),
    };
