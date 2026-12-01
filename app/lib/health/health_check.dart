import '../gen/config.dart';
import '../session.dart';

enum CheckState { ok, warn, fail }

class CheckResult {
  const CheckResult(this.name, this.state, this.detail);
  final String name;
  final CheckState state;
  final String detail;
}

/// Module health check of the service page: link, identity, command
/// channel, IMU stream, calibration, GPS, module outbox, clock, server,
/// phone queue. Every check says what was measured.
Future<List<CheckResult>> runHealthCheck(Session s) async {
  final out = <CheckResult>[];
  CheckResult r(String n, CheckState st, String d) => CheckResult(n, st, d);

  final connected = s.state == LinkState.connected;
  out.add(
    connected
        ? r(
            'Bluetooth link',
            (s.mtu ?? 0) >= protocol.ble.mtu.min ? CheckState.ok : CheckState.warn,
            '${s.moduleName} · MTU ${s.mtu} (min ${protocol.ble.mtu.min})',
          )
        : r('Bluetooth link', CheckState.fail, s.moduleId == null ? 'no module selected' : 'not connected'),
  );
  if (!connected) return out;

  final sw = Stopwatch()..start();
  final ok = await s.pingModule();
  sw.stop();
  out.add(
    ok
        ? r('Command channel', CheckState.ok, 'TIME_SYNC answered in ${sw.elapsedMilliseconds} ms')
        : r('Command channel', CheckState.fail, 'no answer to TIME_SYNC'),
  );

  final info = s.info;
  out.add(
    info == null
        ? r('Module identity', CheckState.fail, 'DeviceInfo not read')
        : r(
            'Module identity',
            CheckState.ok,
            '${info.deviceId} · firmware ${info.firmwareVersion} · boot ${info.bootId}',
          ),
  );

  final last = s.lastSummary;
  final age = s.lastSummaryAt == null ? null : DateTime.now().difference(s.lastSummaryAt!).inMilliseconds;
  out.add(
    last == null || age == null || age > gateway.health.summaryMaxAgeMs
        ? r('IMU stream', CheckState.fail, last == null ? 'no summaries' : 'last summary ${age! ~/ 1000} s ago')
        : r(
            'IMU stream',
            last.samples > 0 ? CheckState.ok : CheckState.fail,
            '${last.samples} samples per ${last.windowMs} ms window (${device.imu.sampleRateHz} Hz expected)',
          ),
  );

  if (last != null) {
    out.add(
      r(
        'Calibration',
        last.calibrated ? CheckState.ok : CheckState.warn,
        last.calibrated ? 'mounting calibrated' : 'not calibrated: only IMPACT is detected — hold CAL 2–7 s',
      ),
    );
    final gps = last.hasGps() ? last.gps : null;
    out.add(
      gps == null
          ? r('GPS', CheckState.warn, 'no fix')
          : r(
              'GPS',
              CheckState.ok,
              gps.simulated
                  ? 'demo track (DEMO on)'
                  : '${gps.satellites} satellites · HDOP ${gps.hdop.toStringAsFixed(1)}',
            ),
    );
  }

  final ob = s.outbox;
  if (ob != null) {
    final pending = ob.eventsPending + ob.summariesPending;
    out.add(
      r(
        'Module outbox',
        pending > gateway.health.outboxPendingWarn ? CheckState.warn : CheckState.ok,
        '$pending waiting · ${ob.droppedSummaries} summaries dropped',
      ),
    );
  }

  out.add(
    s.clockOffsetKnown
        ? r('Clock', CheckState.ok, 'module time anchored to the phone')
        : r('Clock', CheckState.warn, 'no clock anchor yet'),
  );

  final server = await s.serverReady();
  out.add(
    server == null
        ? r('Server', CheckState.ok, '${s.apiUrl} ready · upload ${s.uploader.online ? 'online' : 'waiting'}')
        : r('Server', CheckState.fail, server),
  );

  out.add(
    r(
      'Phone queue',
      s.queued > gateway.health.outboxPendingWarn ? CheckState.warn : CheckState.ok,
      '${s.queued} records waiting · ${s.uploader.sent} sent',
    ),
  );
  return out;
}
