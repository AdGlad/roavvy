import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:country_lookup/country_lookup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../invite/invite.dart';
import 'lit_globe_style.dart';
import 'share_card_data.dart';
import 'share_card_renderer.dart';
import 'share_card_style.dart';
import '../play/daily_quests.dart' show recordQuestEvent, QuestEvent;

/// Shares one finished card file. Swappable in tests.
typedef ShareCardSender =
    Future<void> Function(String path, String text, Rect? origin);

Future<void> _shareWithSheet(String path, String text, Rect? origin) =>
    Share.shareXFiles(
      [XFile(path, mimeType: 'image/png')],
      text: text,
      subject: 'My travels, mapped by Roavvy',
      sharePositionOrigin: origin,
    );

/// The share text that travels with the image.
const String kShareCardText =
    'My travels so far, mapped by Roavvy · roavvy.com';

/// The styles offered, in swipe order (M304; M306 adds two more).
final shareCardStylesProvider = Provider<List<ShareCardStyle>>((ref) {
  List<CountryPolygon> polygons;
  try {
    polygons = ref.watch(polygonsProvider);
  } catch (_) {
    polygons = const [];
  }
  return [LitGlobeStyle(polygons)];
});

/// The person's name for the card, if they have one (Sign in with Apple
/// often doesn't share it).
final shareCardDisplayNameProvider = Provider<String?>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  final name = user?.displayName?.trim();
  return (name == null || name.isEmpty) ? null : name;
});

/// Opens the share preview sheet (M305).
///
/// [codes] overrides the visited set (the scan result passes its totals);
/// [newCodes] are the countries the scan just found. [onShared] runs after
/// the share sheet closes (the Map menu awards XP there).
Future<void> showShareCardSheet(
  BuildContext context, {
  Iterable<String>? codes,
  Iterable<String> newCodes = const <String>[],
  VoidCallback? onShared,
  ShareCardSender? send,
  String text = kShareCardText,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder:
        (_) => ShareCardSheet(
          codes: codes?.toList(),
          newCodes: newCodes.toList(),
          onShared: onShared,
          send: send ?? _shareWithSheet,
          text: text,
        ),
  );
}

class ShareCardSheet extends ConsumerStatefulWidget {
  const ShareCardSheet({
    super.key,
    this.codes,
    this.newCodes = const <String>[],
    this.onShared,
    this.send = _shareWithSheet,
    this.tempDir,
    this.text = kShareCardText,
    this.inviteSend,
  });

  /// The text shared with the image (a badge share names the badge, M363).
  final String text;

  /// Where the card file is written (tests); defaults to the temp folder.
  final Future<Directory> Function()? tempDir;

  /// Sends the "Invite friends" text (tests); defaults to the share sheet.
  final InviteSender? inviteSend;

  final List<String>? codes;
  final List<String> newCodes;
  final VoidCallback? onShared;
  final ShareCardSender send;

  @override
  ConsumerState<ShareCardSheet> createState() => _ShareCardSheetState();
}

class _ShareCardSheetState extends ConsumerState<ShareCardSheet> {
  static const _kStyle = 'share_card.style';
  static const _kFormat = 'share_card.format';
  static const _kLevel = 'share_card.show_level';
  static const _kName = 'share_card.show_name';

  ShareCardFormat _format = ShareCardFormat.story;
  int _styleIndex = 0;
  bool _showLevel = true;
  bool _showName = false;
  bool _sharing = false;
  ShareCardData? _base;
  Object? _error;
  final _page = PageController();
  final Map<String, ui.Image> _previews = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _page.dispose();
    for (final i in _previews.values) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await _prefs();
      final styles = ref.read(shareCardStylesProvider);
      if (prefs != null) {
        final f = prefs.getString(_kFormat);
        _format = ShareCardFormat.values.firstWhere(
          (v) => v.name == f,
          orElse: () => ShareCardFormat.story,
        );
        final s = styles.indexWhere((v) => v.id == prefs.getString(_kStyle));
        _styleIndex = s < 0 ? 0 : s;
        _showLevel = prefs.getBool(_kLevel) ?? true;
        _showName = prefs.getBool(_kName) ?? false;
      }
      final visits = await ref.read(effectiveVisitsProvider.future);
      final trips = await ref.read(tripListProvider.future);
      _base = ShareCardData.build(
        visits: visits,
        trips: trips,
        codes: widget.codes,
        newCodes: widget.newCodes,
      );
    } catch (e) {
      _error = e;
    }
    if (!mounted) return;
    setState(() {});
    if (_styleIndex > 0 && _page.hasClients) _page.jumpToPage(_styleIndex);
  }

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> _remember() async {
    final prefs = await _prefs();
    if (prefs == null) return;
    final styles = ref.read(shareCardStylesProvider);
    await prefs.setString(_kFormat, _format.name);
    await prefs.setString(_kStyle, styles[_styleIndex].id);
    await prefs.setBool(_kLevel, _showLevel);
    await prefs.setBool(_kName, _showName);
  }

  ShareCardData? _data() {
    final base = _base;
    if (base == null) return null;
    final level = ref.read(xpNotifierProvider).levelLabel;
    final name = ref.read(shareCardDisplayNameProvider);
    return base.copyWith(
      levelLabel: _showLevel && level.isNotEmpty ? level : null,
      displayName: _showName ? name : null,
      clearLevel: !_showLevel || level.isEmpty,
      clearName: !_showName || name == null,
    );
  }

  ui.Image? _preview(ShareCardStyle style, ShareCardData data) {
    final key = '${style.id}/${_format.name}/$_showLevel/$_showName';
    return _previews[key] ??= ShareCardRenderer.renderImage(
      style,
      data,
      _format,
    );
  }

  Future<void> _share(ShareCardStyle style, ShareCardData data) async {
    setState(() => _sharing = true);
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final png = await ShareCardRenderer.renderPng(style, data, _format);
      final file = await ShareCardRenderer.writeTemp(
        png,
        style,
        _format,
        tempDir: widget.tempDir,
      );
      unawaited(_remember());
      await widget.send(file.path, widget.text, origin);
      // M360: a shared card completes the share quest.
      recordQuestEvent(ref.read, QuestEvent.shareCompleted);
      widget.onShared?.call();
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

  @override
  Widget build(BuildContext context) {
    final styles = ref.watch(shareCardStylesProvider);
    final data = _data();
    final text = Theme.of(context).textTheme;
    final hasName = ref.watch(shareCardDisplayNameProvider) != null;
    final style = styles[_styleIndex.clamp(0, styles.length - 1)];

    final maxPreviewH = MediaQuery.sizeOf(context).height * 0.5;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Share your travels', style: text.titleLarge),
          const SizedBox(height: 12),
          SizedBox(
            height: maxPreviewH,
            child:
                _error != null
                    ? const Center(child: Text("Couldn't load your travels."))
                    : data == null
                    ? const Center(child: CircularProgressIndicator())
                    : PageView.builder(
                      controller: _page,
                      itemCount: styles.length,
                      onPageChanged: (i) => setState(() => _styleIndex = i),
                      itemBuilder:
                          (_, i) => Center(
                            child: AspectRatio(
                              aspectRatio: _format.aspectRatio,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: RawImage(
                                  key: Key(
                                    'share-card-preview-${styles[i].id}',
                                  ),
                                  image: _preview(styles[i], data),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                    ),
          ),
          if (styles.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < styles.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          i == _styleIndex
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SegmentedButton<ShareCardFormat>(
            key: const Key('share-card-format'),
            segments: [
              for (final f in ShareCardFormat.values)
                ButtonSegment(
                  value: f,
                  label: Text(
                    f == ShareCardFormat.story ? 'Story 9:16' : 'Post 4:5',
                  ),
                ),
            ],
            selected: {_format},
            onSelectionChanged: (s) => setState(() => _format = s.first),
          ),
          SwitchListTile(
            key: const Key('share-card-show-level'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Show my level'),
            value: _showLevel,
            onChanged: (v) => setState(() => _showLevel = v),
          ),
          if (hasName)
            SwitchListTile(
              key: const Key('share-card-show-name'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Show my name'),
              value: _showName,
              onChanged: (v) => setState(() => _showName = v),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('share-card-share'),
            icon:
                _sharing
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.ios_share),
            label: const Text('Share image'),
            onPressed:
                data == null || _sharing ? null : () => _share(style, data),
          ),
          // M369: referral link, no personal data (structure phase only).
          if (ref.watch(uxV3FlagsProvider).structure)
            Builder(
              builder:
                  (btnContext) => TextButton.icon(
                    key: const Key('share-card-invite'),
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Invite friends to Roavvy'),
                    onPressed:
                        () => shareInvite(
                          btnContext,
                          ref.read(inviteAnalyticsProvider),
                          source: InviteSource.shareCard,
                          send: widget.inviteSend,
                        ),
                  ),
            ),
        ],
      ),
    );
  }
}
