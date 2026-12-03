/// One record received from the module and kept until the backend
/// acknowledges it (spec §6.10, §7.3).
enum RecordKind { event, summary }

class Record {
  const Record({
    required this.kind,
    required this.seqEpoch,
    required this.seq,
    required this.bootId,
    required this.uptimeMs,
    required this.bytes,
    required this.receivedAtMs,
  });

  final RecordKind kind;
  final int seqEpoch;
  final int seq;
  final int bootId;
  final int uptimeMs;
  final List<int> bytes; // the protobuf message exactly as the module sent it
  final int receivedAtMs;

  bool get isEvent => kind == RecordKind.event;
}

/// The queue between the BLE link and the uploader. Inserting a record that
/// is already queued (a replay after a reconnect) is a no-op.
abstract class OutboxStore {
  /// Returns false if the record was already queued.
  Future<bool> add(Record r);

  /// Oldest seq_epoch with pending records, or null when empty.
  Future<int?> oldestEpoch();

  /// Pending records of one epoch, oldest first.
  Future<List<Record>> pending(int seqEpoch, RecordKind kind, int limit);

  /// Remove what the backend acknowledged.
  Future<void> ack(int seqEpoch, {required int eventsUpTo, required int summariesUpTo});

  Future<int> count();

  /// Keep at most [max] records: the oldest summaries go, events never.
  Future<void> trim(int max);
}

/// In-memory store: tests and the fallback when SQLite is unavailable.
class MemoryOutboxStore implements OutboxStore {
  final List<Record> _records = [];

  bool _same(Record a, Record b) => a.kind == b.kind && a.seqEpoch == b.seqEpoch && a.seq == b.seq;

  @override
  Future<bool> add(Record r) async {
    if (_records.any((x) => _same(x, r))) return false;
    _records.add(r);
    return true;
  }

  @override
  Future<int?> oldestEpoch() async {
    if (_records.isEmpty) return null;
    final first = _records.reduce((a, b) => a.receivedAtMs <= b.receivedAtMs ? a : b);
    return first.seqEpoch;
  }

  @override
  Future<List<Record>> pending(int seqEpoch, RecordKind kind, int limit) async {
    final out = _records.where((r) => r.seqEpoch == seqEpoch && r.kind == kind).toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return out.take(limit).toList();
  }

  @override
  Future<void> ack(int seqEpoch, {required int eventsUpTo, required int summariesUpTo}) async {
    _records.removeWhere((r) => r.seqEpoch == seqEpoch && r.seq <= (r.isEvent ? eventsUpTo : summariesUpTo));
  }

  @override
  Future<int> count() async => _records.length;

  @override
  Future<void> trim(int max) async {
    final summaries = _records.where((r) => !r.isEvent).toList()
      ..sort((a, b) => a.receivedAtMs.compareTo(b.receivedAtMs));
    var over = _records.length - max;
    for (final s in summaries) {
      if (over <= 0) break;
      _records.remove(s);
      over--;
    }
  }
}
