// M268: the shirt as it looked on the design page, kept for each cart item
// so the cart can show it (dimmed) while Printful makes the official mockup.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// The design-page snapshot per cart item: in memory for this session, and
/// as a PNG in the app's support folder so it survives a restart.
class CartPreviews {
  CartPreviews._();

  static final Map<String, ui.Image> _images = {};
  static final Map<String, Uint8List> _bytes = {};

  /// Where previews are kept; tests point it at a temp folder.
  @visibleForTesting
  static Future<Directory> Function() directory =
      () async => Directory(
        '${(await getApplicationSupportDirectory()).path}/cart_previews',
      );

  /// Keeps [image] for [cartItemId]; writes it to disk in the background.
  static void put(String cartItemId, ui.Image image) {
    _images[cartItemId] = image;
    unawaited(_write(cartItemId, image));
  }

  static Future<void> _write(String id, ui.Image image) async {
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final dir = await directory();
      await dir.create(recursive: true);
      await File('${dir.path}/$id.png').writeAsBytes(data.buffer.asUint8List());
    } catch (e) {
      debugPrint('[MERCH] CartPreviewWriteFailed id=$id $e');
    }
  }

  /// This session's snapshot for [cartItemId], if any.
  static ui.Image? image(String cartItemId) => _images[cartItemId];

  /// The saved snapshot's bytes, from an earlier session.
  static Future<Uint8List?> load(String cartItemId) async {
    final hit = _bytes[cartItemId];
    if (hit != null) return hit;
    try {
      final f = File('${(await directory()).path}/$cartItemId.png');
      if (!await f.exists()) return null;
      return _bytes[cartItemId] = await f.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static void clear() {
    _images.clear();
    _bytes.clear();
  }
}

/// Whether there's a snapshot for [cartItemId] this session.
bool hasCartPreview(String cartItemId) =>
    CartPreviews.image(cartItemId) != null;
