import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';
import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import '../session.dart';
import 'accel_chart.dart';
import 'theme.dart';
import 'widgets.dart';

/// Page 1 — the vehicle this phone rides in: module status, trip,
/// acceleration, vehicle bus, warnings to the driver, events.
class MonitorPage extends StatelessWidget {
  const MonitorPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _ConnectionPanel(session: s),
        if (s.state == LinkState.scanning || (s.moduleId == null && s.found.isNotEmpty)) _ScanPanel(session: s),
        if (s.state == LinkState.connected || s.lastSummary != null) ...[
          _WarningsPanel(session: s),
          _TripPanel(session: s),
          Panel(
            title: 'Acceleration',
            trailing: _legend(),
            children: [
              AccelChart(summaries: List.of(s.history), limitG: dashboard.chart.gLimit),
              const SizedBox(height: 6),
              Text(
                'Each bar: one ${device.summary.periodMs ~/ 1000} s window, min–max; line: mean',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const _BusPanel(),
          _StatusPanel(session: s),
          if (s.recentEvents.isNotEmpty) _EventsPanel(events: s.recentEvents),
        ],
      ],
    );
  }

  Widget _legend() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, color: Palette.blue),
      const Text(' long  ', style: TextStyle(fontSize: 14)),
      Container(width: 12, height: 12, color: Palette.paleBlue),
      const Text(' lat', style: TextStyle(fontSize: 14)),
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

class _TripPanel extends StatelessWidget {
  const _TripPanel({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session.lastSummary;
    final gps = s != null && s.hasGps() ? s.gps : null;
    final start = session.tripStartedAt;
    String dur() {
      if (start == null) return '—';
      final d = DateTime.now().difference(start);
      return '${d.inHours > 0 ? '${d.inHours}:' : ''}${(d.inMinutes % 60).toString().padLeft(d.inHours > 0 ? 2 : 1, '0')}:'
          '${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    }

    return Panel(
      title: 'Trip',
      trailing: s == null ? null : Chip2(s.tripState.name.replaceAll('_', ' '), on: s.tripState == TripState.IN_TRIP),
      children: [
        Row(
          children: [
            Expanded(child: BigValue(gps == null ? '—' : (gps.speedMps * 3.6).toStringAsFixed(0), 'km/h')),
            Expanded(child: BigValue(dur(), 'in trip')),
            Expanded(child: BigValue((session.tripDistanceM / 1000).toStringAsFixed(1), 'km')),
            Expanded(
              child: BigValue(
                '${session.tripEvents}',
                'events',
                color: session.tripEvents > 0 ? Palette.warning : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Vehicle bus (CAN): filled by the bus adapter (ТЗ §6.14).
class _BusPanel extends StatelessWidget {
  const _BusPanel();

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Vehicle bus',
    trailing: Chip2('No adapter', on: false),
    children: [
      Row(
        children: const [
          Expanded(child: BigValue('—', 'engine hours')),
          Expanded(child: BigValue('—', 'fuel used, l')),
          Expanded(child: BigValue('—', 'odometer, km')),
          Expanded(child: BigValue('—', 'rpm')),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Connect the CAN bus adapter to read engine hours, fuel, odometer and rpm',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session.lastSummary;
    final gps = s != null && s.hasGps() ? s.gps : null;
    final up = session.uploader;
    Widget ind(String label, bool ok, String value, {bool warn = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(Icons.circle, size: 14, color: ok ? Palette.blue : (warn ? Palette.warning : Palette.alarm)),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 18))),
          Text(value, style: TextStyle(fontSize: 17, color: Palette.text2)),
        ],
      ),
    );
    return Panel(
      title: 'Module',
      children: [
        ind('Bluetooth', session.state == LinkState.connected, session.mtu == null ? '—' : 'MTU ${session.mtu}'),
        ind('Ignition', s?.ignition ?? false, (s?.ignition ?? false) ? 'on' : 'off', warn: true),
        ind('IMU', (s?.samples ?? 0) > 0, s == null ? '—' : '${s.samples} samples/window'),
        ind('Calibration', s?.calibrated ?? false, (s?.calibrated ?? false) ? 'done' : 'needed', warn: true),
        ind(
          'GPS',
          gps != null,
          gps == null ? 'no fix' : (gps.simulated ? 'demo track' : '${gps.satellites} sat'),
          warn: true,
        ),
        ind('Demo mode', !(s?.demoMode ?? false), (s?.demoMode ?? false) ? 'on' : 'off', warn: true),
        ind('Upload', up.online, '${session.queued} queued · ${up.sent} sent', warn: true),
        if (session.outbox != null)
          ind(
            'Module outbox',
            session.outbox!.eventsPending + session.outbox!.summariesPending < 50,
            '${session.outbox!.eventsPending} ev · ${session.outbox!.summariesPending} sum',
            warn: true,
          ),
      ],
    );
  }
}

class _EventsPanel extends StatelessWidget {
  const _EventsPanel({required this.events});
  final List<Event> events;

  Color _color(Event e) => switch (e.severity) {
    Severity.CRITICAL => Palette.alarm,
    Severity.WARN => Palette.warning,
    _ => Palette.blue,
  };

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Events',
    children: [
      for (final e in events)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(Icons.circle, size: 12, color: _color(e)),
              const SizedBox(width: 10),
              Expanded(child: Text(e.type.name.replaceAll('_', ' '), style: const TextStyle(fontSize: 18))),
              if (e.peakG > 0) Text('${e.peakG.toStringAsFixed(2)} g', style: TextStyle(color: Palette.text2)),
              if (e.injected) Text('  demo', style: TextStyle(fontSize: 14, color: Palette.text3)),
            ],
          ),
        ),
    ],
  );
}
