/// The one XP status ladder (M362, ADR-199 decision 2).
///
/// XP levels are the only everyday status in the app. Every surface that
/// shows a level (Map level chip, Journey header, level-up moment, levels
/// sheet, share cards) reads names, emoji, thresholds and colours from here.
/// Personas live only in the annual recap.
library;

/// One rung of the ladder.
class LevelDef {
  const LevelDef({
    required this.level,
    required this.name,
    required this.emoji,
    required this.xpRequired,
    required this.colorValue,
  });

  /// 1-indexed level.
  final int level;

  /// Display name, e.g. "Navigator".
  final String name;

  /// One emoji for the level.
  final String emoji;

  /// Total XP at which this level starts.
  final int xpRequired;

  /// Chip colour as 0xAARRGGBB. Every colour keeps white text at a contrast
  /// of at least 4.5:1 (12 pt bold labels).
  final int colorValue;

  @override
  String toString() => 'LevelDef($level $name)';
}

/// The XP levels, in order. Pure Dart so the web app and tests share it.
abstract final class LevelTable {
  /// Every level, index = level - 1. Thresholds strictly increase from 0.
  ///
  /// Names align with the commerce tier names (ADR-091); Voyager and Pioneer
  /// bridge Pathfinder and Legend.
  static const List<LevelDef> levels = [
    LevelDef(
      level: 1,
      name: 'Traveller',
      emoji: '🌱',
      xpRequired: 0,
      colorValue: 0xFF0F6E66,
    ),
    LevelDef(
      level: 2,
      name: 'Explorer',
      emoji: '🧭',
      xpRequired: 100,
      colorValue: 0xFF00796B,
    ),
    LevelDef(
      level: 3,
      name: 'Navigator',
      emoji: '🗺️',
      xpRequired: 250,
      colorValue: 0xFF1565C0,
    ),
    LevelDef(
      level: 4,
      name: 'Globetrotter',
      emoji: '✈️',
      xpRequired: 500,
      colorValue: 0xFF3949AB,
    ),
    LevelDef(
      level: 5,
      name: 'Pathfinder',
      emoji: '🌍',
      xpRequired: 1000,
      colorValue: 0xFF5E35B1,
    ),
    LevelDef(
      level: 6,
      name: 'Voyager',
      emoji: '⚓',
      xpRequired: 2000,
      colorValue: 0xFF8E24AA,
    ),
    LevelDef(
      level: 7,
      name: 'Pioneer',
      emoji: '🔭',
      xpRequired: 4000,
      colorValue: 0xFFAD1457,
    ),
    LevelDef(
      level: 8,
      name: 'Legend',
      emoji: '🏆',
      xpRequired: 8000,
      colorValue: 0xFF8A5A00,
    ),
  ];

  /// Number of levels.
  static int get count => levels.length;

  /// The top level.
  static LevelDef get max => levels.last;

  /// The definition of [level], clamped into 1..[count].
  static LevelDef forLevel(int level) =>
      levels[(level < 1 ? 1 : (level > count ? count : level)) - 1];

  /// The level reached with [totalXp] XP.
  static LevelDef forXp(int totalXp) {
    for (var i = levels.length - 1; i >= 0; i--) {
      if (totalXp >= levels[i].xpRequired) return levels[i];
    }
    return levels.first;
  }

  /// The level after [level], or null at the top.
  static LevelDef? next(int level) =>
      level >= count ? null : forLevel(level + 1);

  /// The level named [name], or null for an unknown name.
  static LevelDef? byName(String name) {
    for (final l in levels) {
      if (l.name == name) return l;
    }
    return null;
  }

  /// Names in order (index = level - 1).
  static List<String> get names => [for (final l in levels) l.name];

  /// Emoji in order (index = level - 1).
  static List<String> get emojis => [for (final l in levels) l.emoji];

  /// Thresholds in order (index = level - 1).
  static List<int> get thresholds => [for (final l in levels) l.xpRequired];
}
