import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import 'share_card_data.dart';
import 'share_card_style.dart';

/// Draws a share card at full size straight to an image (M303, ADR-193).
///
/// No widget tree and no `RepaintBoundary`: the style paints onto a
/// [ui.PictureRecorder] canvas that is exactly the output size.
class ShareCardRenderer {
  const ShareCardRenderer._();

  static ui.Image renderImage(
    ShareCardStyle style,
    ShareCardData data,
    ShareCardFormat format, {
    double t = 1,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, format.width.toDouble(), format.height.toDouble()),
    );
    style.paint(canvas, data, format, t: t);
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(format.width, format.height);
    } finally {
      picture.dispose();
    }
  }

  /// The card as PNG bytes.
  static Future<Uint8List> renderPng(
    ShareCardStyle style,
    ShareCardData data,
    ShareCardFormat format,
  ) async {
    final image = renderImage(style, data, format);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('PNG encoding failed');
      return bytes.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// Writes [png] to the temp folder as `roavvy-<style>-<format>.png`.
  static Future<File> writeTemp(
    Uint8List png,
    ShareCardStyle style,
    ShareCardFormat format, {
    Future<Directory> Function()? tempDir,
  }) async {
    final dir = await (tempDir ?? getTemporaryDirectory)();
    final file = File('${dir.path}/roavvy-${style.id}-${format.name}.png');
    await file.writeAsBytes(png, flush: true);
    return file;
  }
}
