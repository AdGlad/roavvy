import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_kind.dart';
import 'notification_prefs.dart';

// M366 (ADR-199): one notification policy for every scheduler.
//
// HOW THE DAILY CAP WORKS WITH PRE-SCHEDULED NOTIFICATIONS
// Local notifications are handed to the OS ahead of time, so the cap cannot
// be applied at delivery. Instead the policy keeps every *request* (what each
// scheduler would like to send, and when) and *reconciles*: it plans the
// whole schedule from all requests and the user's settings, then diffs the
// plan against what the OS already holds (cancel what lost, schedule what
// won). Planning:
//   1. drop types the user switched off;
//   2. move times out of quiet hours (evening: pull back before quiet hours
//      start if that is still ahead, else the morning after; early morning:
//      to the end of quiet hours);
//   3. drop local days already used by a delivered notification;
//   4. per local day keep ONE: highest priority, then earliest, then lowest id.
// Reconcile runs whenever a request changes, when settings change and on app
// open/resume. A scheduled notification whose time has passed is counted as
// delivered for its day. Because the requests are kept, a loser comes back
// by itself when the winner is cancelled or its type is switched off.
//
// Immediate notifications (achievements) go through [NotificationPolicy.notify]:
// dropped while the app is in the foreground, deferred to the morning during
// quiet hours, else sent only if they win today.
//
// Foreground: scheduled notifications are handed to the OS with iOS
// foreground presentation off, so one that falls due while the app is open is
// not shown (Android shows it; Android is secondary, see the M366 PR).

/// One notification a scheduler wants to send.
@immutable
class NotificationRequest {
  const NotificationRequest({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.target,
    this.at,
    this.timeSensitive = false,
    this.thread,
  });

  /// OS notification id; a later request with the same id replaces it.
  final int id;
  final NotificationKind kind;
  final String title;
  final String body;

  /// Local wall-clock delivery time; null means now.
  final DateTime? at;
  final NotificationTarget target;
  final bool timeSensitive;

  /// iOS thread / Android group.
  final String? thread;

  String get payload => target.payload;

  NotificationRequest copyWith({DateTime? at}) => NotificationRequest(
    id: id,
    kind: kind,
    title: title,
    body: body,
    target: target,
    at: at ?? this.at,
    timeSensitive: timeSensitive,
    thread: thread,
  );

  /// Content signature: a change re-schedules the OS notification.
  String get signature => '$title|$body|$payload|$timeSensitive|$thread';

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'body': body,
    'at': at?.millisecondsSinceEpoch,
    'payload': payload,
    'ts': timeSensitive,
    'thread': thread,
  };

  static NotificationRequest? fromJson(Map<String, Object?> j) {
    final kind = NotificationKind.parse(j['kind'] as String?);
    final target = NotificationTarget.fromPayload(j['payload'] as String?);
    final id = j['id'];
    if (kind == null || target == null || id is! int) return null;
    final at = j['at'];
    return NotificationRequest(
      id: id,
      kind: kind,
      title: j['title'] as String? ?? '',
      body: j['body'] as String? ?? '',
      target: target,
      at: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      timeSensitive: j['ts'] == true,
      thread: j['thread'] as String?,
    );
  }
}

/// What the policy hands to the OS. [NotificationService] implements it;
/// tests pass a fake.
abstract interface class NotificationSink {
  /// Shows [request] now.
  Future<void> show(NotificationRequest request);

  /// Schedules [request] at [at], hidden if the app is in the foreground then.
  Future<void> schedule(NotificationRequest request, DateTime at);

  Future<void> cancel(int id);
}

/// Local-date key, e.g. `2026-12-18`.
String localDayKey(DateTime t) {
  final l = t.isUtc ? t.toLocal() : t;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}';
}

/// [t] moved out of quiet hours (see the file comment). [now] decides whether
/// an evening time can still be pulled back.
DateTime adjustForQuietHours(DateTime t, DateTime now, NotificationPrefs p) {
  if (!p.isQuiet(t)) return t;
  final s = p.quietStartMinutes;
  final e = p.quietEndMinutes;
  final m = t.hour * 60 + t.minute;
  DateTime at(int dayOffset, int minutes) =>
      DateTime(t.year, t.month, t.day + dayOffset, minutes ~/ 60, minutes % 60);
  final crossesMidnight = s > e;
  if (crossesMidnight && m >= s) {
    // Evening: an hour before quiet hours start, if still ahead.
    final pullBack = at(0, s).subtract(const Duration(hours: 1));
    if (pullBack.isAfter(now) && !p.isQuiet(pullBack)) return pullBack;
    return at(1, e);
  }
  return at(0, e);
}

/// The plan: request id → delivery time, at most one per local day.
/// [usedDays] are days a notification was already delivered.
Map<int, DateTime> planNotifications({
  required Iterable<NotificationRequest> requests,
  required NotificationPrefs prefs,
  required DateTime now,
  Set<String> usedDays = const {},
}) {
  final best = <String, (NotificationRequest, DateTime)>{};
  for (final r in requests) {
    if (!prefs.allows(r.kind)) continue;
    final at = adjustForQuietHours(r.at ?? now, now, prefs);
    if (at.isBefore(now)) continue;
    final day = localDayKey(at);
    if (usedDays.contains(day)) continue;
    final cur = best[day];
    if (cur == null || _beats(r, at, cur.$1, cur.$2)) best[day] = (r, at);
  }
  return {for (final w in best.values) w.$1.id: w.$2};
}

bool _beats(
  NotificationRequest a,
  DateTime aAt,
  NotificationRequest b,
  DateTime bAt,
) {
  if (a.kind.priority != b.kind.priority) {
    return a.kind.priority < b.kind.priority;
  }
  if (aAt != bAt) return aAt.isBefore(bAt);
  return a.id < b.id;
}

class _Scheduled {
  _Scheduled(this.at, this.kind, this.signature);
  final DateTime at;
  final NotificationKind kind;
  final String signature;
}

/// Applies the user's settings, quiet hours, one-a-day cap, foreground rule
/// and deep links to every notification (M366). See the file comment.
class NotificationPolicy {
  NotificationPolicy({
    required this.sink,
    required this.loadPrefs,
    required this.isForeground,
    this.scanNudgeCopy,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _stateKey = 'notif_policy_state_v1';

  final NotificationSink sink;
  final Future<NotificationPrefs> Function() loadPrefs;
  final bool Function() isForeground;

  /// Personal scan nudge copy (from the last trip); null: generic.
  final Future<({String title, String body})> Function()? scanNudgeCopy;
  final DateTime Function() _clock;

  DateTime now() => _clock();

  final _requests = <int, NotificationRequest>{};
  final _scheduled = <int, _Scheduled>{};

  /// Local day → kind of the notification delivered that day.
  final _used = <String, NotificationKind>{};
  bool _loaded = false;
  Future<void> _tail = Future.value();

  /// Runs [fn] after every earlier call: schedulers run concurrently on app
  /// open and must not interleave read-modify-write of the state.
  Future<T> _locked<T>(Future<T> Function() fn) {
    final result = _tail.then((_) => fn());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Wants [request] delivered at its time (or now). Replaces any request
  /// with the same id.
  Future<void> schedule(NotificationRequest request) => _locked(() async {
    await _load();
    _requests[request.id] = request;
    await _reconcile(clearIfLost: [request.id]);
  });

  /// Replaces every request of [kind] with [requests]. [clearIds] are OS ids
  /// the caller used before (e.g. the memory batch slots); any of them not
  /// scheduled by the plan is cancelled.
  Future<void> replaceKind(
    NotificationKind kind,
    List<NotificationRequest> requests, {
    Iterable<int> clearIds = const [],
  }) => _locked(() async {
    await _load();
    _requests.removeWhere((_, r) => r.kind == kind);
    for (final r in requests) {
      _requests[r.id] = r;
    }
    await _reconcile(clearIfLost: [...clearIds, ...requests.map((r) => r.id)]);
  });

  /// Withdraws the request [id] (and cancels it in the OS).
  Future<void> cancel(int id) => _locked(() async {
    await _load();
    _requests.remove(id);
    await _reconcile(clearIfLost: [id]);
  });

  /// Sends [request] now if allowed. Returns true when it was shown.
  /// Dropped in the foreground, deferred to the morning during quiet hours,
  /// dropped when today's one notification is taken by something as or more
  /// important.
  Future<bool> notify(NotificationRequest request) => _locked(() async {
    await _load();
    final prefs = await loadPrefs();
    if (!prefs.allows(request.kind)) return false;
    if (isForeground()) return false;
    final now = _clock();
    _settleDue(now);
    if (prefs.isQuiet(now)) {
      _requests[request.id] = request.copyWith(
        at: adjustForQuietHours(now, now, prefs),
      );
      await _reconcileWith(prefs, now, clearIfLost: [request.id]);
      return false;
    }
    final today = localDayKey(now);
    final todaysWinner =
        planNotifications(
          requests: [
            ..._requests.values.where((r) => r.id != request.id),
            request.copyWith(at: now),
          ],
          prefs: prefs,
          now: now,
          usedDays: _used.keys.toSet(),
        ).entries.where((e) => localDayKey(e.value) == today).firstOrNull;
    if (todaysWinner?.key != request.id) return false;
    _requests.remove(request.id);
    await sink.show(request);
    _used[today] = request.kind;
    await _reconcileWith(prefs, now);
    return true;
  });

  /// Re-plans from the stored requests (app open/resume, settings changed).
  Future<void> reconcile() => _locked(() async {
    await _load();
    await _reconcile();
  });

  /// The planned schedule (id → time), for tests and debugging.
  @visibleForTesting
  Map<int, DateTime> get scheduledForTest => {
    for (final e in _scheduled.entries) e.key: e.value.at,
  };

  Future<void> _reconcile({Iterable<int> clearIfLost = const []}) async =>
      _reconcileWith(await loadPrefs(), _clock(), clearIfLost: clearIfLost);

  Future<void> _reconcileWith(
    NotificationPrefs prefs,
    DateTime now, {
    Iterable<int> clearIfLost = const [],
  }) async {
    _settleDue(now);
    // Forget requests long past and used days older than a week.
    final cutoff = now.subtract(const Duration(days: 1));
    _requests.removeWhere((_, r) => r.at != null && r.at!.isBefore(cutoff));
    final oldest = localDayKey(now.subtract(const Duration(days: 7)));
    _used.removeWhere((day, _) => day.compareTo(oldest) < 0);

    final plan = planNotifications(
      requests: _requests.values,
      prefs: prefs,
      now: now,
      usedDays: _used.keys.toSet(),
    );

    for (final id in _scheduled.keys.toList()) {
      final s = _scheduled[id]!;
      final r = _requests[id];
      if (plan[id] != s.at || r == null || r.signature != s.signature) {
        await sink.cancel(id);
        _scheduled.remove(id);
      }
    }
    for (final e in plan.entries) {
      if (_scheduled.containsKey(e.key)) continue;
      final r = _requests[e.key]!;
      await sink.schedule(r, e.value);
      _scheduled[e.key] = _Scheduled(e.value, r.kind, r.signature);
    }
    // Ids the caller used that the plan did not keep: also cancel anything an
    // older build (or the flag-off path) left in the OS under them.
    for (final id in clearIfLost.toSet()) {
      if (!_scheduled.containsKey(id)) await sink.cancel(id);
    }
    await _save();
  }

  /// Scheduled ones whose time has passed were delivered: their day is used.
  void _settleDue(DateTime now) {
    final due = [
      for (final e in _scheduled.entries)
        if (!e.value.at.isAfter(now)) e.key,
    ];
    for (final id in due) {
      final s = _scheduled.remove(id)!;
      _used[localDayKey(s.at)] = s.kind;
      _requests.remove(id);
    }
  }

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_stateKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, Object?>;
      for (final r in (j['requests'] as List? ?? const [])) {
        final req = NotificationRequest.fromJson(
          (r as Map).cast<String, Object?>(),
        );
        if (req != null) _requests[req.id] = req;
      }
      for (final s in (j['scheduled'] as List? ?? const [])) {
        final m = (s as Map).cast<String, Object?>();
        final kind = NotificationKind.parse(m['kind'] as String?);
        final id = m['id'];
        final at = m['at'];
        if (kind == null || id is! int || at is! int) continue;
        _scheduled[id] = _Scheduled(
          DateTime.fromMillisecondsSinceEpoch(at),
          kind,
          m['sig'] as String? ?? '',
        );
      }
      final used = (j['used'] as Map? ?? const {}).cast<String, Object?>();
      for (final e in used.entries) {
        final kind = NotificationKind.parse(e.value as String?);
        if (kind != null) _used[e.key] = kind;
      }
    } catch (_) {
      // Corrupt state: start clean; the next reconcile rebuilds it.
    }
  }

  Future<void> _save() async {
    final j = {
      'requests': [for (final r in _requests.values) r.toJson()],
      'scheduled': [
        for (final e in _scheduled.entries)
          {
            'id': e.key,
            'at': e.value.at.millisecondsSinceEpoch,
            'kind': e.value.kind.name,
            'sig': e.value.signature,
          },
      ],
      'used': {for (final e in _used.entries) e.key: e.value.name},
    };
    try {
      await (await SharedPreferences.getInstance()).setString(
        _stateKey,
        jsonEncode(j),
      );
    } catch (_) {}
  }
}
