import 'dart:async';
import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:http/http.dart' as http;

import '../gen/config.dart';
import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import 'clock.dart';
import 'record.dart';

/// What the module is (the batch header), as last read from DeviceInfo.
class ModuleIdentity {
  const ModuleIdentity({required this.deviceId, required this.seqEpoch, required this.bootId});
  final String deviceId;
  final int seqEpoch;
  final int bootId;
}

/// Sends queued records to POST /api/v1/ingest (spec §7.3): events right
/// away, summaries every flush interval; exponential backoff on failure;
/// what the backend acknowledged is removed and reported to [onAcked]
/// (the session forwards it to the module as CMD_ACK).
class Uploader {
  Uploader({
    required this.store,
    required this.clock,
    required this.client,
    required this.baseUrl,
    required this.token,
    required this.gatewayName,
    required this.onAcked,
    this.now = _wallMs,
  });

  final OutboxStore store;
  final ClockAnchors clock;
  final http.Client client;
  String baseUrl;
  String token;
  final String gatewayName;
  final void Function(int seqEpoch, int eventsUpTo, int summariesUpTo) onAcked;
  final int Function() now;

  ModuleIdentity? identity;
  String? driverId;

  int sent = 0;
  int? lastSentAtMs;
  String? lastError;
  bool online = false;

  Timer? _timer;
  bool _busy = false;
  bool _again = false;
  int _backoffMs = gateway.retry.initialBackoffMs;
  int _notBeforeMs = 0;

  static int _wallMs() => DateTime.now().millisecondsSinceEpoch;

  void start() {
    _timer ??= Timer.periodic(Duration(milliseconds: gateway.uploader.flushIntervalMs), (_) => flush());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// A new event was queued: send now (unless backing off).
  void eventQueued() => flush();

  /// The network came back: retry immediately.
  void networkRestored() {
    _backoffMs = gateway.retry.initialBackoffMs;
    _notBeforeMs = 0;
    flush();
  }

  /// One upload round: every pending epoch, oldest first.
  Future<void> flush() async {
    if (_busy) {
      _again = true;
      return;
    }
    if (now() < _notBeforeMs || identity == null || baseUrl.isEmpty) return;
    _busy = true;
    try {
      do {
        _again = false;
        final epoch = await store.oldestEpoch();
        if (epoch == null) break;
        if (!await _sendOne(epoch)) break;
      } while (_again || (await store.oldestEpoch()) != null);
    } finally {
      _busy = false;
    }
  }

  TelemetryBatch buildBatch(int epoch, List<Record> events, List<Record> summaries) {
    final id = identity!;
    final batch = TelemetryBatch(
      deviceId: id.deviceId,
      seqEpoch: epoch,
      gateway: gatewayName,
      events: events.map((r) => Event.fromBuffer(r.bytes)),
      summaries: summaries.map((r) => Summary.fromBuffer(r.bytes)),
    );
    if (driverId != null) batch.driverId = driverId!;
    // The offset belongs to one boot: the current one, when this epoch is
    // the module's current epoch; other boots are estimated by the backend.
    if (epoch == id.seqEpoch) {
      final offset = clock.offset(epoch, id.bootId);
      if (offset != null) {
        batch
          ..bootId = id.bootId
          ..clockOffsetMs = Int64(offset);
      }
    }
    return batch;
  }

  Future<bool> _sendOne(int epoch) async {
    final events = await store.pending(epoch, RecordKind.event, 1 << 30);
    final summaries = await store.pending(epoch, RecordKind.summary, gateway.uploader.maxSummariesPerBatch);
    if (events.isEmpty && summaries.isEmpty) return false;
    final batch = buildBatch(epoch, events, summaries);
    try {
      final resp = await client
          .post(
            Uri.parse(baseUrl + gateway.api.ingestPath),
            headers: {'Content-Type': 'application/x-protobuf', 'Authorization': 'Bearer $token'},
            body: batch.writeToBuffer(),
          )
          .timeout(Duration(milliseconds: gateway.uploader.requestTimeoutMs));
      if (resp.statusCode != 202) {
        _fail('HTTP ${resp.statusCode}: ${resp.body.length > 200 ? resp.body.substring(0, 200) : resp.body}');
        return false;
      }
      final ack = IngestAck.fromBuffer(resp.bodyBytes);
      await store.ack(epoch, eventsUpTo: ack.ackedEventSeq, summariesUpTo: ack.ackedSummarySeq);
      sent += events.length + summaries.length;
      lastSentAtMs = now();
      lastError = null;
      online = true;
      _backoffMs = gateway.retry.initialBackoffMs;
      onAcked(epoch, ack.ackedEventSeq, ack.ackedSummarySeq);
      return true;
    } on Exception catch (e) {
      _fail(e.toString());
      return false;
    }
  }

  void _fail(String why) {
    lastError = why;
    online = false;
    _notBeforeMs = now() + _backoffMs;
    _backoffMs = min((_backoffMs * gateway.retry.multiplier).round(), gateway.retry.maxBackoffMs);
  }
}
