import 'package:material_ui/material_ui.dart';

import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import '../session.dart';
import 'theme.dart';

/// The driver's single screen (ТЗ §7.2): connection, vehicle state, live
/// values, recent events, queue, developer panel.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('FleetPulse Driver'),
          actions: [
            IconButton(
              tooltip: 'Server settings',
              icon: const Icon(Icons.settings),
              onPressed: () => _settings(context),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _ConnectionCard(session: session),
            if (session.state == LinkState.scanning || (session.moduleId == null && session.found.isNotEmpty))
              _ScanResults(session: session),
            if (session.lastSummary != null) _StateCard(summary: session.lastSummary!, info: session.info),
            if (session.recentEvents.isNotEmpty) _EventsCard(events: session.recentEvents),
            _QueueCard(session: session),
            if (session.state == LinkState.connected) _DevPanel(session: session),
          ],
        ),
      ),
    );
  }

  Future<void> _settings(BuildContext context) async {
    final url = TextEditingController(text: session.apiUrl);
    final token = TextEditingController(text: session.token);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Server'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: url,
              decoration: const InputDecoration(labelText: 'API URL'),
            ),
            TextField(
              controller: token,
              decoration: const InputDecoration(labelText: 'Ingest token'),
              obscureText: true,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) await session.saveSettings(url.text, token.text);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: palette.textSecondary)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, {required this.on, this.color});
  final String label;
  final bool on;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(right: 6, bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: on ? (color ?? palette.primary) : palette.pale,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(label, style: TextStyle(color: on ? palette.onPrimary : palette.textSecondary, fontSize: 13)),
  );
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final status = switch (s.state) {
      LinkState.idle => 'No module selected',
      LinkState.scanning => 'Looking for modules…',
      LinkState.connecting => 'Connecting to ${s.moduleName}…',
      LinkState.connected => 'Connected to ${s.moduleName} · MTU ${s.mtu ?? '-'}',
      LinkState.reconnecting => 'Reconnecting to ${s.moduleName}…',
    };
    return _Section(
      title: 'MODULE',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(status, style: Theme.of(context).textTheme.titleMedium),
          if (s.info != null)
            Text(
              '${s.info!.deviceId} · firmware ${s.info!.firmwareVersion}',
              style: TextStyle(color: palette.textSecondary),
            ),
          if (s.error != null) Text(s.error!, style: TextStyle(color: palette.alarm)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: s.state == LinkState.scanning ? null : s.scan,
                icon: const Icon(Icons.bluetooth_searching),
                label: Text(s.moduleId == null ? 'Find module' : 'Change module'),
              ),
              if (s.moduleId != null) OutlinedButton(onPressed: s.forget, child: const Text('Forget')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScanResults extends StatelessWidget {
  const _ScanResults({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'MODULES NEARBY',
    child: Column(
      children: [
        if (session.found.isEmpty) const Text('None yet: is the module powered?'),
        for (final d in session.found.values)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.sensors),
            title: Text(d.name.isEmpty ? d.id : d.name),
            subtitle: Text('${d.rssi} dBm'),
            onTap: () => session.choose(d),
          ),
      ],
    ),
  );
}

class _StateCard extends StatelessWidget {
  const _StateCard({required this.summary, required this.info});
  final Summary summary;
  final DeviceInfo? info;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final gps = s.hasGps() ? s.gps : null;
    String g(double v) => v.toStringAsFixed(2);
    return _Section(
      title: 'VEHICLE',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            children: [
              _Badge('Ignition', on: s.ignition),
              _Badge(s.tripState.name.replaceAll('_', ' '), on: s.tripState == TripState.IN_TRIP),
              _Badge(s.calibrated ? 'Calibrated' : 'Not calibrated', on: s.calibrated, color: palette.primary),
              if (s.demoMode) _Badge('DEMO', on: true, color: palette.warning),
            ],
          ),
          Text(
            'a_long ${g(s.aLongMin)}…${g(s.aLongMax)} g · a_lat ${g(s.aLatMin)}…${g(s.aLatMax)} g · '
            'peak ${g(s.aPeak)} g',
          ),
          Text(
            gps == null
                ? 'GPS: no fix'
                : 'GPS: ${gps.satellites} sat · ${(gps.speedMps * 3.6).toStringAsFixed(0)} km/h',
          ),
        ],
      ),
    );
  }
}

class _EventsCard extends StatelessWidget {
  const _EventsCard({required this.events});
  final List<Event> events;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'RECENT EVENTS',
    child: Column(
      children: [
        for (final e in events)
          Row(
            children: [
              Icon(
                Icons.circle,
                size: 10,
                color: e.severity == Severity.CRITICAL
                    ? palette.alarm
                    : e.severity == Severity.WARN
                    ? palette.warning
                    : palette.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '#${e.seq} ${e.type.name}${e.peakG > 0 ? ' · ${e.peakG.toStringAsFixed(2)} g' : ''}'
                  '${e.injected ? ' · injected' : ''}',
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class _QueueCard extends StatelessWidget {
  const _QueueCard({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final up = session.uploader;
    final last = up.lastSentAtMs == null
        ? 'never'
        : '${((DateTime.now().millisecondsSinceEpoch - up.lastSentAtMs!) / 1000).round()} s ago';
    return _Section(
      title: 'UPLOAD',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Badge(up.online ? 'Online' : 'Offline', on: up.online),
              Text('queued ${session.queued} · sent ${up.sent} · last $last'),
            ],
          ),
          if (session.outbox != null)
            Text(
              'module outbox: ${session.outbox!.eventsPending} events, ${session.outbox!.summariesPending} summaries',
              style: TextStyle(color: palette.textSecondary),
            ),
          if (up.lastError != null) Text(up.lastError!, style: TextStyle(color: palette.alarm)),
          if (session.apiUrl.isEmpty) Text('Set the server in ⚙', style: TextStyle(color: palette.warning)),
        ],
      ),
    );
  }
}

class _DevPanel extends StatelessWidget {
  const _DevPanel({required this.session});
  final Session session;

  Future<void> _run(BuildContext context, Command c) async {
    final r = await session.send(c);
    if (!context.mounted) return;
    final text = r == null ? 'No answer' : (r.ok ? '${c.type.name}: ok' : '${c.type.name}: ${r.message}');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final demo = session.lastSummary?.demoMode ?? session.info?.demoMode ?? false;
    return Card(
      child: ExpansionTile(
        title: const Text('Developer panel'),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        expandedAlignment: Alignment.centerLeft,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => _run(context, Command(type: CommandType.CMD_CALIBRATE_LEVEL)),
                child: const Text('Calibrate level'),
              ),
              for (final axis in const ['+X', '-X', '+Y', '-Y'])
                OutlinedButton(
                  onPressed: () => _run(context, Command(type: CommandType.CMD_CALIBRATE_FORWARD, axis: axis)),
                  child: Text('Forward $axis'),
                ),
              OutlinedButton(
                onPressed: () => _run(context, Command(type: CommandType.CMD_IGNITION_ON)),
                child: const Text('Ignition ON'),
              ),
              OutlinedButton(
                onPressed: () => _run(context, Command(type: CommandType.CMD_IGNITION_OFF)),
                child: const Text('Ignition OFF'),
              ),
              for (final p in const [1000, 5000])
                OutlinedButton(
                  onPressed: () => _run(context, Command(type: CommandType.CMD_SET_SUMMARY_PERIOD, periodMs: p)),
                  child: Text('Summary ${p ~/ 1000} s'),
                ),
              if (demo)
                for (final t in const [EventType.HARSH_BRAKING, EventType.HARSH_CORNERING, EventType.IMPACT])
                  FilledButton.tonal(
                    onPressed: () => _run(context, Command(type: CommandType.CMD_INJECT_EVENT, eventType: t)),
                    child: Text('Inject ${t.name}'),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
