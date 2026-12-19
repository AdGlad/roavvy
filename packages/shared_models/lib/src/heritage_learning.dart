import 'heritage_search.dart' show stripHtmlTags;

/// The Heritage Daily learning card's words (M374, ADR-200, flag
/// `heritage_v2`). Pure.
///
/// - [whySentences]: UNESCO selection criteria (i)–(x) in plain words, for
///   "Why it's World Heritage".
/// - [memorableLine]: the one line to remember — the server's `hook` (M376),
///   else the first sentence of the site's description, at most
///   [maxLineChars] characters.
abstract final class HeritageLearning {
  /// Longest memorable line shown on the card.
  static const int maxLineChars = 140;

  /// UNESCO criteria (i)–(x) as short, plain sentences.
  static const Map<String, String> criteriaSentences = {
    'i': 'A masterpiece of human creativity',
    'ii': 'Shows how cultures shared ideas over time',
    'iii': 'A rare witness to a culture or civilisation',
    'iv': 'An outstanding example of buildings or landscapes from a key '
        'time in history',
    'v': 'A traditional way of living on the land or sea',
    'vi': 'Linked to events, beliefs or ideas of world importance',
    'vii': 'Exceptional natural beauty',
    'viii': "An outstanding record of Earth's history",
    'ix': 'A living example of how ecosystems evolve',
    'x': 'A vital home for rare plants and wildlife',
  };

  /// Roman-numeral order, so the card always reads (i) before (x).
  static const List<String> _order = [
    'i',
    'ii',
    'iii',
    'iv',
    'v',
    'vi',
    'vii',
    'viii',
    'ix',
    'x',
  ];

  /// "iv", "(iv)", " IV " → "iv"; null when it isn't one of (i)–(x).
  static String? normaliseCriterion(String code) {
    final c = code.trim().toLowerCase().replaceAll(RegExp(r'[()\s]'), '');
    return criteriaSentences.containsKey(c) ? c : null;
  }

  /// The plain sentence for one criterion code; null when unknown.
  static String? criterionSentence(String code) {
    final c = normaliseCriterion(code);
    return c == null ? null : criteriaSentences[c];
  }

  /// Sentences for a site's [criteria], in (i)–(x) order, without
  /// duplicates; unknown codes are skipped.
  static List<String> whySentences(Iterable<String> criteria) {
    final codes = criteria.map(normaliseCriterion).whereType<String>().toSet();
    return [
      for (final c in _order)
        if (codes.contains(c)) criteriaSentences[c]!,
    ];
  }

  /// The memorable line: [hook] when the server sent one, else the first
  /// sentence of [description]; null when neither has text.
  static String? memorableLine({String? hook, String? description}) {
    final h = hook?.trim();
    if (h != null && h.isNotEmpty) return clamp(h);
    final d = description == null ? null : stripHtmlTags(description).trim();
    if (d == null || d.isEmpty) return null;
    return clamp(firstSentence(d));
  }

  // Short words that end with a full stop but don't end a sentence.
  static const _abbreviations = {
    'st',
    'mt',
    'ft',
    'dr',
    'mr',
    'mrs',
    'ms',
    'no',
    'c',
    'ca',
    'approx',
    'e.g',
    'i.e',
    'vs',
    'etc',
  };

  /// The first sentence of [text] (up to and including its full stop, "!"
  /// or "?"). Abbreviations like "St." and "c." don't end a sentence.
  static String firstSentence(String text) {
    final t = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final ends = RegExp(r'[.!?](?=\s+["“(]?[A-Z0-9])');
    for (final m in ends.allMatches(t)) {
      final before = t.substring(0, m.start);
      final word = before.split(' ').last.toLowerCase();
      if (t[m.start] == '.' &&
          (_abbreviations.contains(word) ||
              // A single initial: "J. R. Tolkien".
              RegExp(r'^[a-z]$').hasMatch(word))) {
        continue;
      }
      return t.substring(0, m.end);
    }
    return t;
  }

  /// [text] cut at a word boundary to at most [max] characters, ending
  /// with "…" when cut.
  static String clamp(String text, {int max = maxLineChars}) {
    if (text.length <= max) return text;
    final cut = text.substring(0, max - 1);
    final space = cut.lastIndexOf(' ');
    final head = (space > max ~/ 2 ? cut.substring(0, space) : cut).trimRight();
    return '${head.replaceAll(RegExp(r'[,;:.\-–—]+$'), '')}…';
  }
}
