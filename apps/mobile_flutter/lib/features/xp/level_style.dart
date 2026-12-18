import 'package:flutter/painting.dart';
import 'package:shared_models/shared_models.dart';

/// The chip colour of [level] from [LevelTable] (M362). White text on it
/// meets 4.5:1.
Color levelColour(int level) => Color(LevelTable.forLevel(level).colorValue);
