import 'dart:ui';

import 'share_card_data.dart';

/// The two share sizes (M303, ADR-193).
enum ShareCardFormat {
  /// Instagram / Facebook / WhatsApp Story, TikTok, Reels.
  story(1080, 1920, 'Story', top: 250, bottom: 340),

  /// Instagram / Facebook feed post and messages.
  post(1080, 1350, 'Post', top: 64, bottom: 64);

  const ShareCardFormat(
    this.width,
    this.height,
    this.label, {
    required this.top,
    required this.bottom,
  });

  final int width;
  final int height;
  final String label;

  /// Space the social apps cover with their own buttons; nothing important
  /// goes there.
  final double top;
  final double bottom;

  Size get size => Size(width.toDouble(), height.toDouble());
  double get aspectRatio => width / height;
}

/// One look for a share card.
///
/// [paint] is called with `t = 1` for the still image and with
/// `t = frame / (frames - 1)` for each video frame (M307), so the image and
/// the video always match.
abstract class ShareCardStyle {
  const ShareCardStyle();

  /// Stable id, stored in preferences and analytics.
  String get id;

  /// Shown in the share sheet.
  String get label;

  void paint(
    Canvas canvas,
    ShareCardData data,
    ShareCardFormat format, {
    double t = 1,
  });
}
