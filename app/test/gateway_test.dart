import 'package:fixnum/fixnum.dart';
import 'package:fleetpulse_driver/gateway/clock.dart';
import 'package:fleetpulse_driver/gateway/record.dart';
import 'package:fleetpulse_driver/gateway/uploader.dart';
import 'package:fleetpulse_driver/gen/config.dart';
import 'package:fleetpulse_driver/gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const epoch = 0xA1B2C3D4;

Record event(int seq, {int boot = 3, int uptime = 1000, int at = 0}) => Record(
  kind: RecordKind.event,
  seqEpoch: epoch,
  seq: seq,
  bootId: boot,
  uptimeMs: uptime,
  bytes: (Event(
    seq: seq,
    seqEpoch: epoch,
    uptimeMs: Int64(uptime),
    bootId: boot,
    type: EventType.IMPACT,
  )).writeToBuffer(),
  receivedAtMs: at,
);

Record summary(int seq, {int at = 0}) => Record(
  kind: RecordKind.summary,
  seqEpoch: epoch,
  seq: seq,
  bootId: 3,
  uptimeMs: seq * 1000,
  bytes: Summary(seq: seq, uptimeMs: Int64(seq * 1000), bootId: 3).writeToBuffer(),
  receivedAtMs: at,
);

void main() {
  group('MemoryOutboxStore', () {
    test('a replayed record is not queued twice', () async {
      final s = MemoryOutboxStore();
      expect(await s.add(event(5)), isTrue);
      expect(await s.add(event(5)), isFalse);
      expect(await s.count(), 1);
    });

    test('ack removes by kind and epoch', () async {
      final s = MemoryOutboxStore();
      for (final r in [event(1), event(2), summary(10), summary(11)]) {
        await s.add(r);
      }
      await s.ack(epoch, eventsUpTo: 1, summariesUpTo: 10);
      expect((await s.pending(epoch, RecordKind.event, 10)).map((r) => r.seq), [2]);
      expect((await s.pending(epoch, RecordKind.summary, 10)).map((r) => r.seq), [11]);
    });

    test('trim drops the oldest summaries, never events', () async {
      final s = MemoryOutboxStore();
      for (var i = 0; i < 5; i++) {
        await s.add(summary(i + 1, at: i));
      }
      await s.add(event(1, at: 0));
      await s.trim(3);
      expect(await s.count(), 3);
      expect((await s.pending(epoch, RecordKind.event, 10)).length, 1);
      expect((await s.pending(epoch, RecordKind.summary, 10)).map((r) => r.seq), [4, 5]);
    });
  });

  test('clock anchor keeps the first measurement of a boot', () {
    final c = ClockAnchors()
      ..measure(seqEpoch: epoch, bootId: 3, uptimeMs: 5000, readStartMs: 100000, readEndMs: 100040)
      ..measure(seqEpoch: epoch, bootId: 3, uptimeMs: 9000, readStartMs: 200000, readEndMs: 200400);
    expect(c.offset(epoch, 3), 100020 - 5000);
    expect(c.offset(epoch, 4), isNull);
  });

  group('Uploader', () {
    late MemoryOutboxStore store;
    late ClockAnchors clock;
    late List<(int, int, int)> acks;
    var nowMs = 1000000;

    Uploader make(http.Client client) => Uploader(
      store: store,
      clock: clock,
      client: client,
      baseUrl: 'http://api',
      token: 'tok',
      gatewayName: 'app/test',
      onAcked: (e, ev, s) => acks.add((e, ev, s)),
      now: () => nowMs,
    )..identity = const ModuleIdentity(deviceId: 'fp-1', seqEpoch: epoch, bootId: 3);

    setUp(() {
      store = MemoryOutboxStore();
      clock = ClockAnchors()..measure(seqEpoch: epoch, bootId: 3, uptimeMs: 1000, readStartMs: 5000, readEndMs: 5000);
      acks = [];
      nowMs = 1000000;
    });

    test('sends a batch, removes what is acknowledged, reports the ACK', () async {
      late TelemetryBatch got;
      final up = make(
        MockClient((req) async {
          expect(req.url.toString(), 'http://api${gateway.api.ingestPath}');
          expect(req.headers['Authorization'], 'Bearer tok');
          got = TelemetryBatch.fromBuffer(req.bodyBytes);
          return http.Response.bytes(IngestAck(ackedEventSeq: 2, ackedSummarySeq: 11).writeToBuffer(), 202);
        }),
      );
      for (final r in [event(1), event(2), summary(10), summary(11)]) {
        await store.add(r);
      }
      await up.flush();
      expect(got.deviceId, 'fp-1');
      expect(got.gateway, 'app/test');
      expect(got.events.map((e) => e.seq), [1, 2]);
      expect(got.summaries.map((s) => s.seq), [10, 11]);
      expect(got.bootId, 3);
      expect(got.clockOffsetMs.toInt(), 4000);
      expect(await store.count(), 0);
      expect(acks, [(epoch, 2, 11)]);
    });

    test('summaries per batch are capped; the rest follows in the same round', () async {
      var posts = 0;
      final up = make(
        MockClient((req) async {
          posts++;
          final b = TelemetryBatch.fromBuffer(req.bodyBytes);
          expect(b.summaries.length, lessThanOrEqualTo(gateway.uploader.maxSummariesPerBatch));
          return http.Response.bytes(IngestAck(ackedSummarySeq: b.summaries.last.seq).writeToBuffer(), 202);
        }),
      );
      final n = gateway.uploader.maxSummariesPerBatch * 2 + 1;
      for (var i = 1; i <= n; i++) {
        await store.add(summary(i));
      }
      await up.flush();
      expect(posts, 3);
      expect(await store.count(), 0);
    });

    test('a failure keeps the records and backs off', () async {
      var posts = 0;
      final up = make(
        MockClient((req) async {
          posts++;
          return http.Response('down', 503);
        }),
      );
      await store.add(event(1));
      await up.flush();
      expect(up.online, isFalse);
      expect(up.lastError, contains('503'));
      await up.flush(); // still inside the backoff window
      expect(posts, 1);
      nowMs += gateway.retry.initialBackoffMs;
      await up.flush();
      expect(posts, 2);
      expect(await store.count(), 1);
      expect(acks, isEmpty);
    });

    test('no clock offset for a previous epoch', () {
      final up = make(MockClient((_) async => http.Response('', 500)));
      final b = up.buildBatch(0x1234, [], [summary(1)]);
      expect(b.hasClockOffsetMs(), isFalse);
      expect(b.hasBootId(), isFalse);
    });
  });
}
