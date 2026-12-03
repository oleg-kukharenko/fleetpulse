import 'dart:math' as math;

import '../gen/config.dart';
import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';

const _g = 9.80665;

/// A module in demo mode sits on the bench and its IMU reads ~0: chart the
/// accelerations of its demo route instead, derived from the speed and heading
/// of consecutive windows (the same derivation as the dashboard's demoImu).
List<Summary> demoImu(List<Summary> list, DashboardChartDemoImu cfg) {
  final raw = <(double, double)>[];
  for (var i = 0; i < list.length; i++) {
    final s = list[i], p = i > 0 ? list[i - 1] : null;
    final dt = p == null ? 0.0 : (s.uptimeMs - p.uptimeMs).toInt() / 1000;
    if (p == null || dt <= 0 || dt * 1000 > cfg.maxGapMs || !s.hasGps() || !p.hasGps()) {
      raw.add((0, 0));
      continue;
    }
    final dh = ((((s.gps.headingDeg - p.gps.headingDeg) % 360) + 540) % 360) - 180;
    raw.add(((s.gps.speedMps - p.gps.speedMps) / dt / _g, s.gps.speedMps * (dh * math.pi / 180) / dt / _g));
  }
  final out = <Summary>[];
  for (var i = 0; i < list.length; i++) {
    final win = raw.sublist(math.max(0, i - cfg.smoothWindows + 1), i + 1);
    final lon = win.fold(0.0, (a, r) => a + r.$1) / win.length;
    final lat = win.fold(0.0, (a, r) => a + r.$2) / win.length;
    final t = list[i].uptimeMs.toInt() / 1000;
    double vib(double k) => cfg.vibrationG * (0.5 + 0.5 * math.sin(t * k).abs());
    out.add(
      list[i].deepCopy()
        ..aLongMean = lon
        ..aLongMin = lon - vib(1.7)
        ..aLongMax = lon + vib(2.3)
        ..aLatMean = lat
        ..aLatMin = lat - vib(3.1)
        ..aLatMax = lat + vib(0.9),
    );
  }
  return out;
}
