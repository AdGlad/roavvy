import 'package:drift/drift.dart';

import 'db/roavvy_database.dart';
import '../features/xp/xp_event.dart';

/// Persists and queries [XpEvent] records in the local Drift database.
class XpRepository {
  XpRepository(this._db);

  final RoavvyDatabase _db;

  /// Inserts an [XpEvent] award record.
  Future<void> award(XpEvent event) async {
    await _db
        .into(_db.xpEvents)
        .insert(
          XpEventsCompanion.insert(
            id: event.id,
            reason: event.reason.name,
            amount: event.amount,
            awardedAt: event.awardedAt,
          ),
        );
  }

  /// Inserts [event] unless an event with the same id already exists.
  ///
  /// Returns true when the event was inserted. Used for once-only awards
  /// whose id is a deterministic key (M330).
  Future<bool> awardIfAbsent(XpEvent event) {
    return _db.transaction(() async {
      if (await hasEvent(event.id)) return false;
      await award(event);
      return true;
    });
  }

  /// Whether an XP event with [id] has been recorded.
  Future<bool> hasEvent(String id) async {
    final row =
        await (_db.select(_db.xpEvents)
          ..where((t) => t.id.equals(id))).getSingleOrNull();
    return row != null;
  }

  /// Returns all XP events, ordered by [awardedAt] ascending.
  Future<List<XpEvent>> loadAll() async {
    final rows =
        await (_db.select(_db.xpEvents)
          ..orderBy([(t) => OrderingTerm.asc(t.awardedAt)])).get();
    return rows.map(_rowToEvent).toList();
  }

  /// Returns the sum of all awarded XP.
  Future<int> totalXp() async {
    final query = _db.selectOnly(_db.xpEvents)
      ..addColumns([_db.xpEvents.amount.sum()]);
    final result = await query.getSingleOrNull();
    return result?.read(_db.xpEvents.amount.sum()) ?? 0;
  }

  /// Deletes all XP events.
  Future<void> clearAll() async {
    await _db.delete(_db.xpEvents).go();
  }

  XpEvent _rowToEvent(XpEventRow row) => XpEvent(
    id: row.id,
    reason: XpReason.values.byName(row.reason),
    amount: row.amount,
    awardedAt: row.awardedAt,
  );
}
