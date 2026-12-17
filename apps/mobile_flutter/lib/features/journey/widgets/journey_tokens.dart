import 'package:flutter/material.dart';

/// Journey v2 colour and motion tokens (M325–M344 plan, "UX and visual
/// system"). Gold means achievements and new finds; teal means records; the
/// theme's primary colour means the next goal and the path line.
abstract final class JourneyTokens {
  static const gold = Color(0xFFF5B301);
  static const teal = Color(0xFF0F9D8A);

  /// Next-node radius.
  static const nextRadius = 40.0;

  /// Milestone / cluster radius.
  static const milestoneRadius = 30.0;

  /// Minimum label size on the path.
  static const minLabel = 12.0;

  static const pulse = Duration(seconds: 2);
  static const pathDrawIn = Duration(milliseconds: 900);
  static const nodeDropIn = Duration(milliseconds: 350);
  static const nodeStagger = Duration(milliseconds: 60);
  static const sparkle = Duration(milliseconds: 600);
  static const backToNow = Duration(milliseconds: 400);
}

/// Wording shared with onboarding's privacy page, so the empty-state note
/// says exactly what the user already agreed to (M326).
const kPhotoPrivacyNote =
    'Roavvy reads only location and date from your photos — '
    'not the images themselves. Nothing is uploaded. '
    'Your travel data stays on your device.';
