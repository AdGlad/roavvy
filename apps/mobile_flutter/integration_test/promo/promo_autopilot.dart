// Promo video autopilot (apps/promo_video).
//
// Runs the REAL dev app (real Firebase dev, real PhotoKit scan of photos
// seeded into the simulator) and taps through the journey by itself, so the
// simulator can be screen-recorded. Not a test: under the integration-test
// binding `simctl io recordVideo` captures no frames.
//
//   flutter build ios --simulator --debug --flavor dev \
//     -t integration_test/promo/promo_autopilot.dart \
//     --dart-define=ROAVVY_ENV=dev --dart-define=ROAVVY_COMMERCE=true \
//     --dart-define=ROAVVY_HIDE_ENV_BANNER=true
//
// Prints `PROMO_MARK:<name>` at each segment (record_app.py turns these into
// clip timestamps) and `PROMO_DUMP[step]: ...` with the visible text.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mobile_flutter/main.dart' as app;

void main() {
  unawaited(_autopilot());
  app.main();
}

void _log(String s) {
  // ignore: avoid_print
  print(s);
}

void _mark(String name) => _log('PROMO_MARK:$name');

Future<void> _hold(double seconds) =>
    Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));

Iterable<Element> _elements() sync* {
  final root = WidgetsBinding.instance.rootElement;
  if (root == null) return;
  final stack = <Element>[root];
  while (stack.isNotEmpty) {
    final e = stack.removeLast();
    yield e;
    e.visitChildren(stack.add);
  }
}

String? _textOf(Widget w) {
  if (w is Text) return w.data ?? w.textSpan?.toPlainText();
  if (w is RichText) return w.text.toPlainText();
  return null;
}

bool _offstage(Element e) {
  var hidden = false;
  e.visitAncestorElements((a) {
    final w = a.widget;
    if ((w is Offstage && w.offstage) || (w is TickerMode && !w.enabled)) {
      hidden = true;
      return false;
    }
    return true;
  });
  return hidden;
}

/// Centre of [e] if a tap there would reach it (on screen, not covered).
/// [lenient]: on screen and not offstage is enough — for non-interactive
/// overlays such as the scan replay, whose text ignores pointers.
Offset? _tapPoint(Element e, {bool lenient = false}) {
  final ro = e.renderObject;
  if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
  final c = ro.localToGlobal(ro.size.center(Offset.zero));
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final screen = view.physicalSize / view.devicePixelRatio;
  if (c.dx < 0 || c.dy < 0 || c.dx > screen.width || c.dy > screen.height) {
    return null;
  }
  final result = HitTestResult();
  RendererBinding.instance.hitTestInView(result, c, view.viewId);
  for (final entry in result.path) {
    if (identical(entry.target, ro)) return c;
  }
  if (lenient && !_offstage(e)) return c;
  return null;
}

Offset? _findText(String text, {bool contains = false, bool lenient = false}) {
  for (final e in _elements()) {
    final t = _textOf(e.widget);
    if (t == null) continue;
    if (contains ? t.contains(text) : t.trim() == text) {
      final p = _tapPoint(e, lenient: lenient);
      if (p != null) return p;
    }
  }
  return null;
}

Offset? _findWhere(bool Function(Widget w) test, {bool lenient = false}) {
  for (final e in _elements()) {
    if (test(e.widget)) {
      final p = _tapPoint(e, lenient: lenient);
      if (p != null) return p;
    }
  }
  return null;
}

bool _visible(String text, {bool contains = false, bool lenient = false}) =>
    _findText(text, contains: contains, lenient: lenient) != null;

var _pointer = 900;

Future<void> _tapAt(Offset p) async {
  final id = _pointer++;
  GestureBinding.instance.handlePointerEvent(
    PointerDownEvent(pointer: id, position: p),
  );
  await _hold(0.08);
  GestureBinding.instance.handlePointerEvent(
    PointerUpEvent(pointer: id, position: p),
  );
}

Future<bool> _tap(String text,
    {bool contains = false, double after = 1, bool lenient = false}) async {
  final p = _findText(text, contains: contains, lenient: lenient);
  if (p == null) return false;
  await _tapAt(p);
  await _hold(after);
  return true;
}

/// A slow upward swipe from the middle of the screen (scrolls lists down).
Future<void> _swipeUp({double distance = 420}) async {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  final start = Offset(size.width / 2, size.height * 0.62);
  final id = _pointer++;
  GestureBinding.instance.handlePointerEvent(
    PointerDownEvent(pointer: id, position: start),
  );
  const steps = 24;
  for (var i = 1; i <= steps; i++) {
    await _hold(0.016);
    GestureBinding.instance.handlePointerEvent(
      PointerMoveEvent(
        pointer: id,
        position: start - Offset(0, distance * i / steps),
        delta: Offset(0, -distance / steps),
      ),
    );
  }
  GestureBinding.instance.handlePointerEvent(
    PointerUpEvent(pointer: id, position: start - Offset(0, distance)),
  );
}

Future<bool> _waitFor(
  bool Function() cond, {
  double timeout = 30,
}) async {
  final end = DateTime.now().add(Duration(milliseconds: (timeout * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    if (cond()) return true;
    await _hold(0.25);
  }
  return false;
}

void _dump(String step) {
  final texts = <String>{};
  for (final e in _elements()) {
    final t = _textOf(e.widget);
    if (t == null || t.trim().isEmpty) continue;
    if (_tapPoint(e, lenient: true) == null) continue;
    final s = t.trim().replaceAll('\n', ' ');
    texts.add(s.length > 60 ? '${s.substring(0, 60)}…' : s);
  }
  _log('PROMO_DUMP[$step]: ${texts.take(50).join(' | ')}');
}

Future<void> _autopilot() async {
  // app.main() initialises the binding asynchronously (Firebase etc. first);
  // touching WidgetsBinding.instance before then throws.
  while (true) {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    try {
      WidgetsBinding.instance;
      break;
    } catch (_) {}
  }
  // Wait for the first screen.
  await _waitFor(
    () =>
        WidgetsBinding.instance.rootElement != null &&
        (_visible('Continue anonymously') ||
            _visible('Get started') ||
            _visible('Accept & Continue')),
    timeout: 120,
  );
  await _hold(1.5);
  _dump('first');

  // ── Gates, in whatever order the app shows them ──────────────────
  for (var i = 0; i < 90 && !_visible('Get started'); i++) {
    if (_visible('Accept & Continue')) {
      final box = _findWhere((w) => w is Checkbox);
      if (box != null) await _tapAt(box);
      await _hold(0.6);
      await _tap('Accept & Continue', after: 2);
      _dump('afterTerms');
    } else if (_visible('Continue anonymously')) {
      await _tap('Continue anonymously', after: 3);
      _dump('afterLogin');
    } else {
      await _hold(1);
    }
  }
  _dump('onboarding1');

  // ── Onboarding ───────────────────────────────────────────────────
  _mark('onboarding');
  await _hold(3);
  await _tap('Get started', after: 3);
  _dump('onboarding2');
  _mark('privacy');
  await _tap('Got it', after: 3);
  _dump('onboarding3');

  // ── Real scan of the seeded photos, then the live replay ────────
  _mark('scan');
  // "Scan my photos" may close onboarding and leave the map's scan nudge
  // ("New countries may be waiting → Scan now") or its Scan Photos button.
  for (var i = 0; i < 30; i++) {
    if (_visible('Scanning your travels', contains: true, lenient: true)) break;
    if (await _tap('Scan my photos', after: 1.5)) continue;
    if (await _tap('Scan now', after: 1.5)) continue;
    if (await _tap('Scan Photos', after: 1.5)) continue;
    await _hold(1);
    if (i % 5 == 0) _dump('toScan$i');
  }
  for (var i = 0; i < 160; i++) {
    await _hold(1);
    if (i % 6 == 0) _dump('scan$i');
    if (!_visible('Scanning your travels', contains: true, lenient: true)) break;
  }
  _mark('summary');
  await _hold(5);
  _dump('result');
  final close =
      _findWhere((w) => w is Icon && w.icon == Icons.close, lenient: true);
  if (close != null) await _tapAt(close);
  await _hold(2);
  // The finished replay keeps its Skip/Stop header over the map; Skip ends it.
  if (await _tap('Skip', lenient: true, after: 2.5)) _dump('afterSkip');
  _dump('afterResult');

  // Any celebration sheets left over.
  for (var i = 0; i < 4; i++) {
    if (await _tap('Continue', after: 1.5)) continue;
    if (await _tap('Done', after: 1.5)) continue;
    if (await _tap('Awesome', contains: true, after: 1.5)) continue;
    break;
  }

  // ── Tabs ─────────────────────────────────────────────────────────
  _mark('tab_Map');
  await _tap('Map', lenient: true, after: 4);
  _dump('tab_Map');

  _mark('tab_Journey');
  await _tap('Journey', lenient: true, after: 3);
  _dump('tab_Journey');
  await _swipeUp();
  await _hold(2.5);

  _mark('tab_Stats');
  await _tap('Stats', lenient: true, after: 3);
  _dump('tab_Stats');
  await _swipeUp();
  await _hold(2.5);

  _mark('tab_Tees');
  final tees = await _tap('Tees', lenient: true, after: 5);
  _dump('tab_Tees${tees ? '' : ' (no Tees tab)'}');
  await _swipeUp(distance: 300);
  await _hold(3);
  _dump('tab_Tees2');

  _mark('end');
}
