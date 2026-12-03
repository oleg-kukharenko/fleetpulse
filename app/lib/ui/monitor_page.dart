import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';
import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import '../session.dart';
import 'accel_chart.dart';
import 'demo_imu.dart';
import 'theme.dart';
import 'widgets.dart';

/// The chart's windows: the demo route's accelerations when the module is in
/// demo mode (it sits on the bench), else what its IMU measured.
List<Summary> _chart(List<Summary> history) {
  final list = List.of(history);
  final demo = list.isNotEmpty && list.last.demoMode && dashboard.chart.demoImu.enabled;
  return demo ? demoImu(list, dashboard.chart.demoImu) : list;
}

/// Page 1 — the vehicle this phone rides in: module status, trip,
/// acceleration, vehicle bus, warnings to the driver, events.
class MonitorPage extends StatelessWidget {
  const MonitorPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final live = s.state == LinkState.connected || s.lastSummary != null;
    if (!live) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ConnectionPanel(session: s),
          if (s.state == LinkState.scanning || s.found.isNotEmpty) _ScanPanel(session: s),
        ],
      );
    }
    // One screen, no scrolling: the chart takes the room that is left.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // the Fidus look: a pale-blue main card, grey tiles with big numbers
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(color: Palette.paleFill, borderRadius: BorderRadius.circular(28)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WarningLine(session: s),
                const SizedBox(height: 8),
                _Indicators(session: s),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _TripRow(session: s),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(24)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('Acceleration, g', style: Theme.of(context).textTheme.titleMedium),
                      const Spacer(),
                      Container(width: 12, height: 12, color: Palette.blue),
                      const Text(' long  ', style: TextStyle(fontSize: 14)),
                      Container(width: 12, height: 12, color: Palette.paleBlue),
                      const Text(' lat', style: TextStyle(fontSize: 14)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) =>
                          AccelChart(summaries: _chart(s.history), limitG: dashboard.chart.gLimit, height: c.maxHeight),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _BusRow(vehicle: s.lastSummary?.hasVehicle() ?? false ? s.lastSummary!.vehicle : null, session: s),
          const SizedBox(height: 8),
          _LastEvents(events: s.recentEvents.take(3).toList()),
        ],
      ),
    );
  }
}

/// Module state as one row of icon chips (green-blue ok, amber attention, red fault).
class _Indicators extends StatelessWidget {
  const _Indicators({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session.lastSummary;
    final gps = s != null && s.hasGps() ? s.gps : null;
    final connected = session.state == LinkState.connected;
    Widget chip(IconData icon, String label, Color c) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: c, size: 26),
          Text(label, style: TextStyle(fontSize: 12, color: Palette.text2), maxLines: 1),
        ],
      ),
    );
    final ok = Palette.blue, warn = Palette.warning, bad = Palette.alarm;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          chip(Icons.bluetooth_connected, connected ? 'MTU ${session.mtu}' : 'offline', connected ? ok : bad),
          chip(Icons.key, (s?.ignition ?? false) ? 'ign on' : 'ign off', (s?.ignition ?? false) ? ok : warn),
          chip(Icons.vibration, (s?.samples ?? 0) > 0 ? 'IMU' : 'no IMU', (s?.samples ?? 0) > 0 ? ok : bad),
          chip(
            Icons.straighten,
            (s?.calibrated ?? false) ? 'calib.' : 'no calib',
            (s?.calibrated ?? false) ? ok : warn,
          ),
          chip(
            Icons.gps_fixed,
            gps == null ? 'no fix' : (gps.simulated ? 'demo' : '${gps.satellites} sat'),
            gps == null ? warn : ok,
          ),
          chip(
            Icons.cloud_upload_outlined,
            session.uploader.online ? 'online' : 'queue ${session.queued}',
            session.uploader.online ? ok : warn,
          ),
        ],
      ),
    );
  }
}

/// The most important message for the driver, in one line.
class _WarningLine extends StatelessWidget {
  const _WarningLine({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final me = session.fleet.byDevice(session.info?.deviceId);
    final alerts = me == null ? const [] : session.fleet.alerts.where((a) => a.vehicleId == me.id).toList();
    final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
    String? tip;
    for (final e in session.recentEvents) {
      final a = _WarningsPanel.advice(e.type);
      if (a != null && (session.eventSeenAt[e.seq] ?? DateTime(0)).isAfter(cutoff)) {
        tip = a;
        break;
      }
    }
    final critical = alerts.where((a) => a.severity == 'CRITICAL').toList();
    final (text, color, icon) = critical.isNotEmpty
        ? (critical.first.message, Palette.alarm, Icons.warning_amber_rounded)
        : tip != null
        ? (tip, Palette.warning, Icons.info_outline)
        : alerts.isNotEmpty
        ? (alerts.first.message, Palette.warning, Icons.info_outline)
        : ('Smooth driving — no warnings', Palette.blue, Icons.verified_outlined);
    return Row(
      children: [
        Icon(icon, color: color, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600, color: Palette.text),
          ),
        ),
      ],
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session.lastSummary;
    final gps = s != null && s.hasGps() ? s.gps : null;
    final start = session.tripStartedAt;
    String dur() {
      if (start == null) return '—';
      final d = DateTime.now().difference(start);
      return '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    }

    Widget tile(Widget child) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
        decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(22)),
        child: child,
      ),
    );
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          tile(BigValue(gps == null ? '—' : (gps.speedMps * 3.6).toStringAsFixed(0), 'km/h')),
          tile(BigValue(dur(), s?.tripState == TripState.IN_TRIP ? 'in trip' : 'no trip')),
          tile(BigValue((session.tripDistanceM / 1000).toStringAsFixed(1), 'km')),
          tile(BigValue('${session.tripEvents}', 'events', color: session.tripEvents > 0 ? Palette.warning : null)),
        ],
      ),
    );
  }
}

/// Vehicle bus (CAN) in one row: filled by the bus adapter (ТЗ §6.14).
/// Vehicle bus data from the bus adapter (ТЗ §6.14), as the module put it
/// into its latest summary; tap for every value.
class _BusRow extends StatelessWidget {
  const _BusRow({required this.vehicle, required this.session});
  final VehicleData? vehicle;
  final Session session;

  static String _num(bool has, double v, int digits, String unit) => has ? '${v.toStringAsFixed(digits)} $unit' : '—';

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final codes = v?.activeDtcs ?? 0;
    final line = v == null
        ? 'engine h —  ·  fuel —  ·  odo —  ·  rpm —'
        : [
            'engine h ${_num(v.hasEngineHours(), v.engineHours, 0, '')}'.trim(),
            'odo ${_num(v.hasOdometerKm(), v.odometerKm, 0, 'km')}',
            'rpm ${_num(v.hasEngineRpm(), v.engineRpm, 0, '')}'.trim(),
            'fuel ${_num(v.hasFuelRateLph(), v.fuelRateLph, 1, 'L/h')}',
          ].join('  ·  ');
    final trailing = v == null
        ? 'no adapter'
        : (codes > 0 ? '$codes code${codes == 1 ? '' : 's'}' : '${v.framesPerS} fr/s');
    final trailingColor = v == null ? Palette.text3 : (codes > 0 ? Palette.alarm : Palette.blue);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: v == null ? null : () => _details(context, v),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Icon(Icons.settings_input_component, color: v == null ? Palette.text3 : Palette.blue, size: 22),
            const SizedBox(width: 10),
            Text(
              'CAN',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Palette.text2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: v == null ? Palette.text3 : Palette.text),
              ),
            ),
            Text(
              trailing,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: trailingColor),
            ),
          ],
        ),
      ),
    );
  }

  static const _lamps = [('malfunction (MIL)', 6), ('red stop', 4), ('amber warning', 2), ('protect', 0)];

  void _details(BuildContext context, VehicleData v) {
    final lamps = _lamps.where((l) => (v.dm1Lamps >> l.$2) & 3 == 1).map((l) => l.$1).join(', ');
    final rows = <(String, String)>[
      ('VIN', v.vin.isEmpty ? '—' : v.vin),
      ('Engine speed', _num(v.hasEngineRpm(), v.engineRpm, 0, 'rpm')),
      ('Speed (bus)', _num(v.hasSpeedKmh(), v.speedKmh, 1, 'km/h')),
      ('Coolant', _num(v.hasCoolantC(), v.coolantC, 0, '°C')),
      ('Fuel rate', _num(v.hasFuelRateLph(), v.fuelRateLph, 1, 'L/h')),
      ('Engine hours', _num(v.hasEngineHours(), v.engineHours, 1, 'h')),
      ('Fuel used', _num(v.hasFuelUsedL(), v.fuelUsedL, 0, 'L')),
      ('Odometer', _num(v.hasOdometerKm(), v.odometerKm, 1, 'km')),
      ('Active codes (DM1)', v.activeDtcs == 0 ? 'none' : '${v.activeDtcs}'),
      ('Warning lamps', lamps.isEmpty ? 'off' : lamps),
      ('Bus', '${v.bus.name} · ${v.framesPerS} frames/s · ${v.listenOnly ? 'listen-only' : 'requests on'}'),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vehicle bus'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ProtocolSwitch(current: v.bus, session: session),
            const SizedBox(height: 10),
            for (final (k, val) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(k, style: TextStyle(fontSize: 15, color: Palette.text2)),
                    ),
                    Text(val, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }
}

/// Bus protocol of the adapter: OBD-II (J1962, cars and vans) or J1939
/// (trucks). The module forwards the command; the adapter restarts on the
/// new protocol and the values come back within a few seconds.
class _ProtocolSwitch extends StatelessWidget {
  const _ProtocolSwitch({required this.current, required this.session});
  final VehicleBus current;
  final Session session;

  @override
  Widget build(BuildContext context) => SegmentedButton<VehicleBus>(
    segments: const [
      ButtonSegment(value: VehicleBus.OBD2, label: Text('OBD-II (J1962)')),
      ButtonSegment(value: VehicleBus.J1939, label: Text('J1939')),
    ],
    selected: {current},
    onSelectionChanged: (sel) async {
      final bus = sel.first;
      if (bus == current) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      final r = await session.send(Command(type: CommandType.CMD_SET_VEHICLE_BUS, vehicleBus: bus));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            r?.ok ?? false
                ? 'Adapter switched to ${bus == VehicleBus.OBD2 ? 'OBD-II' : 'J1939'}: values return in a few seconds'
                : 'Not switched: ${r?.message ?? 'module not connected'}',
          ),
        ),
      );
    },
  );
}

class _LastEvents extends StatelessWidget {
  const _LastEvents({required this.events});
  final List<Event> events;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (events.isEmpty) Text('No events yet', style: TextStyle(fontSize: 16, color: Palette.text3)),
      for (final e in events)
        Row(
          children: [
            Icon(
              Icons.circle,
              size: 11,
              color: switch (e.severity) {
                Severity.CRITICAL => Palette.alarm,
                Severity.WARN => Palette.warning,
                _ => Palette.blue,
              },
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(e.type.name.replaceAll('_', ' '), style: const TextStyle(fontSize: 16))),
            if (e.peakG > 0)
              Text('${e.peakG.toStringAsFixed(2)} g', style: TextStyle(fontSize: 15, color: Palette.text2)),
          ],
        ),
    ],
  );
}

class _ConnectionPanel extends StatelessWidget {
  const _ConnectionPanel({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final (title, color) = switch (s.state) {
      LinkState.idle => ('No module selected', Palette.text3),
      LinkState.scanning => ('Looking for modules…', Palette.warning),
      LinkState.connecting => ('Connecting…', Palette.warning),
      LinkState.connected => ('Connected', Palette.blue),
      LinkState.reconnecting => ('Reconnecting…', Palette.warning),
    };
    return Panel(
      children: [
        Row(
          children: [
            StatusDot(color),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                  if (s.moduleName != null) Text(s.moduleName!, style: TextStyle(fontSize: 18, color: Palette.text2)),
                ],
              ),
            ),
          ],
        ),
        if (s.error != null && s.state != LinkState.connected) ...[
          const SizedBox(height: 8),
          Text(s.error!, style: TextStyle(fontSize: 15, color: Palette.alarm)),
        ],
        if (s.state != LinkState.connected) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: s.state == LinkState.scanning ? null : s.scan,
            icon: const Icon(Icons.bluetooth_searching),
            label: Text(s.moduleId == null ? 'Find module' : 'Change module'),
          ),
        ],
      ],
    );
  }
}

class _ScanPanel extends StatelessWidget {
  const _ScanPanel({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Modules nearby',
    children: [
      if (session.found.isEmpty) Text('None yet: is the module powered?', style: TextStyle(color: Palette.text3)),
      for (final d in session.found.values)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.sensors, size: 32, color: Palette.blue),
          title: Text(d.name.isEmpty ? d.id : d.name, style: const TextStyle(fontSize: 20)),
          subtitle: Text('${d.rssi} dBm'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => session.choose(d),
        ),
    ],
  );
}

/// Warnings to the driver: open alerts of this vehicle + advice for the
/// latest harsh events.
class _WarningsPanel extends StatelessWidget {
  const _WarningsPanel({required this.session});
  final Session session;

  static String? advice(EventType t) => switch (t) {
    EventType.HARSH_BRAKING => 'Harsh braking — keep more distance ahead',
    EventType.HARSH_ACCEL => 'Harsh acceleration — pull away smoothly',
    EventType.HARSH_CORNERING => 'Fast cornering — slow down before bends',
    EventType.IMPACT => 'Impact detected — stop safely and check the vehicle',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final me = session.fleet.byDevice(session.info?.deviceId);
    final alerts = me == null ? const [] : session.fleet.alerts.where((a) => a.vehicleId == me.id).take(3).toList();
    final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
    final tips = <String>{
      for (final e in session.recentEvents)
        if (advice(e.type) != null && (session.eventSeenAt[e.seq] ?? DateTime(0)).isAfter(cutoff)) advice(e.type)!,
    };
    if (alerts.isEmpty && tips.isEmpty) {
      return Panel(
        children: [
          Row(
            children: [
              Icon(Icons.verified_outlined, color: Palette.blue, size: 30),
              const SizedBox(width: 12),
              const Expanded(child: Text('Smooth driving — no warnings', style: TextStyle(fontSize: 20))),
            ],
          ),
        ],
      );
    }
    return Panel(
      title: 'Warnings',
      children: [
        for (final a in alerts)
          _line(a.severity == 'CRITICAL' ? Palette.alarm : Palette.warning, a.message, Icons.warning_amber_rounded),
        for (final t in tips) _line(Palette.warning, t, Icons.info_outline),
      ],
    );
  }

  Widget _line(Color c, String text, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: c, size: 26),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 18))),
      ],
    ),
  );
}
