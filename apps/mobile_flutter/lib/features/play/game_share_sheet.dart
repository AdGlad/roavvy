import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import 'daily_quests.dart' show recordQuestEvent, QuestEvent;
import 'game_share_card.dart';

/// Shares a finished card image. Swappable in tests.
typedef GameImageSender =
    Future<void> Function(String path, String text, Rect? origin);

/// Shares plain text (for messages). Swappable in tests.
typedef GameTextSender = Future<void> Function(String text, Rect? origin);

Future<void> _sendImage(String path, String text, Rect? origin) =>
    Share.shareXFiles(
      [XFile(path, mimeType: 'image/png')],
      text: text,
      sharePositionOrigin: origin,
    );

Future<void> _sendText(String text, Rect? origin) =>
    Share.share(text, sharePositionOrigin: origin);

/// Opens the game share sheet (M361): the image card in Story 9:16 or
/// Square 1:1, plus the text version for messages. Either share completes
/// the M360 share quest.
Future<void> showGameShareSheet(
  BuildContext context, {
  required GameCardPainter painter,
  required String text,
  required String title,
  GameImageSender? sendImage,
  GameTextSender? sendText,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder:
        (_) => GameShareSheet(
          painter: painter,
          text: text,
          title: title,
          sendImage: sendImage ?? _sendImage,
          sendText: sendText ?? _sendText,
        ),
  );
}

class GameShareSheet extends ConsumerStatefulWidget {
  const GameShareSheet({
    super.key,
    required this.painter,
    required this.text,
    required this.title,
    this.sendImage = _sendImage,
    this.sendText = _sendText,
    this.tempDir,
  });

  final GameCardPainter painter;

  /// The text share (and the caption with the image).
  final String text;
  final String title;
  final GameImageSender sendImage;
  final GameTextSender sendText;

  /// Where the card file is written (tests); defaults to the temp folder.
  final Future<Directory> Function()? tempDir;

  @override
  ConsumerState<GameShareSheet> createState() => _GameShareSheetState();
}

class _GameShareSheetState extends ConsumerState<GameShareSheet> {
  GameCardFormat _format = GameCardFormat.story;
  bool _sharing = false;
  final Map<GameCardFormat, ui.Image> _previews = {};

  @override
  void dispose() {
    for (final i in _previews.values) {
      i.dispose();
    }
    super.dispose();
  }

  ui.Image _preview() =>
      _previews[_format] ??= GameCardRenderer.renderImage(
        widget.painter,
        _format,
      );

  Rect? _origin() {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _shareImage() async {
    setState(() => _sharing = true);
    final origin = _origin();
    try {
      final png = await GameCardRenderer.renderPng(widget.painter, _format);
      final file = await GameCardRenderer.writeTemp(
        png,
        widget.painter,
        _format,
        tempDir: widget.tempDir,
      );
      await widget.sendImage(file.path, widget.text, origin);
      recordQuestEvent(ref.read, QuestEvent.shareCompleted);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text("Couldn't make your card. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _shareText() async {
    try {
      await widget.sendText(widget.text, _origin());
      recordQuestEvent(ref.read, QuestEvent.shareCompleted);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Could not open share sheet')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxPreviewH = MediaQuery.sizeOf(context).height * 0.45;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          SizedBox(
            height: maxPreviewH,
            child: Center(
              child: AspectRatio(
                aspectRatio: _format.aspectRatio,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: RawImage(
                    key: Key('game-share-preview-${_format.name}'),
                    image: _preview(),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<GameCardFormat>(
            key: const Key('game-share-format'),
            segments: [
              for (final f in GameCardFormat.values)
                ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {_format},
            onSelectionChanged: (s) => setState(() => _format = s.first),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('game-share-image'),
            icon:
                _sharing
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.ios_share),
            label: const Text('Share image'),
            onPressed: _sharing ? null : _shareImage,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('game-share-text'),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Share as text'),
            onPressed: _shareText,
          ),
        ],
      ),
    );
  }
}
