import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'record.dart';

/// The offline queue on the phone (spec §7.3): survives app restarts.
class SqliteOutboxStore implements OutboxStore {
  SqliteOutboxStore._(this._db);
  final Database _db;

  static Future<SqliteOutboxStore> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'outbox.db'),
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE outbox (
          kind INTEGER NOT NULL,
          seq_epoch INTEGER NOT NULL,
          seq INTEGER NOT NULL,
          boot_id INTEGER NOT NULL,
          uptime_ms INTEGER NOT NULL,
          bytes BLOB NOT NULL,
          received_at_ms INTEGER NOT NULL,
          PRIMARY KEY (kind, seq_epoch, seq)
        )'''),
    );
    return SqliteOutboxStore._(db);
  }

  @override
  Future<bool> add(Record r) async {
    final id = await _db.insert('outbox', {
      'kind': r.kind.index,
      'seq_epoch': r.seqEpoch,
      'seq': r.seq,
      'boot_id': r.bootId,
      'uptime_ms': r.uptimeMs,
      'bytes': r.bytes,
      'received_at_ms': r.receivedAtMs,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return id != 0;
  }

  @override
  Future<int?> oldestEpoch() async {
    final rows = await _db.rawQuery('SELECT seq_epoch FROM outbox ORDER BY received_at_ms LIMIT 1');
    return rows.isEmpty ? null : rows.first['seq_epoch'] as int;
  }

  @override
  Future<List<Record>> pending(int seqEpoch, RecordKind kind, int limit) async {
    final rows = await _db.query(
      'outbox',
      where: 'seq_epoch = ? AND kind = ?',
      whereArgs: [seqEpoch, kind.index],
      orderBy: 'seq',
      limit: limit,
    );
    return rows
        .map(
          (r) => Record(
            kind: kind,
            seqEpoch: seqEpoch,
            seq: r['seq'] as int,
            bootId: r['boot_id'] as int,
            uptimeMs: r['uptime_ms'] as int,
            bytes: r['bytes'] as List<int>,
            receivedAtMs: r['received_at_ms'] as int,
          ),
        )
        .toList();
  }

  @override
  Future<void> ack(int seqEpoch, {required int eventsUpTo, required int summariesUpTo}) async {
    await _db.delete(
      'outbox',
      where: 'seq_epoch = ? AND ((kind = ? AND seq <= ?) OR (kind = ? AND seq <= ?))',
      whereArgs: [seqEpoch, RecordKind.event.index, eventsUpTo, RecordKind.summary.index, summariesUpTo],
    );
  }

  @override
  Future<int> count() async => Sqflite.firstIntValue(await _db.rawQuery('SELECT count(*) FROM outbox')) ?? 0;

  @override
  Future<void> trim(int max) async {
    final over = await count() - max;
    if (over <= 0) return;
    await _db.rawDelete(
      'DELETE FROM outbox WHERE rowid IN (SELECT rowid FROM outbox WHERE kind = ? ORDER BY received_at_ms LIMIT ?)',
      [RecordKind.summary.index, over],
    );
  }
}
