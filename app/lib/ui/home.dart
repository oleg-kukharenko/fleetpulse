import 'package:material_ui/material_ui.dart';

import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import '../session.dart';
import 'logo.dart';
import 'theme.dart';
import 'widgets.dart';

/// The driver's single screen (ТЗ §7.2), in the style of the CANLOG app:
/// connection, vehicle state, live values, recent events, upload, developer
/// panel. Header: logo, update (when a newer APK exists), info, settings.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 72,
          titleSpacing: 16,
          title: const FleetPulseLogo(size: 40),
          shape: Border(bottom: BorderSide(color: Palette.line)),
          actions: [
            if (session.release != null) _UpdateButton(session: session),
            IconButton(
              tooltip: 'About',
              iconSize: 30,
              icon: Icon(Icons.info_outline, color: Palette.text),
              onPressed: () => _about(context),
            ),
            IconButton(
              tooltip: 'Server',
              iconSize: 30,
              icon: Icon(Icons.settings_outlined, color: Palette.text),
              onPressed: () => _settings(context),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _ModulePanel(session: session),
            if (session.state == LinkState.scanning || (session.moduleId == null && session.found.isNotEmpty))
              _ScanPanel(session: session),
            if (session.lastSummary != null) _VehiclePanel(summary: session.lastSummary!),
            if (session.recentEvents.isNotEmpty) _EventsPanel(events: session.recentEvents),
            _UploadPanel(session: session),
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
            const SizedBox(height: 14),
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

  Future<void> _about(BuildContext context) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          FleetPulseMark(size: 36),
          SizedBox(width: 12),
          Flexible(child: Text('Quick guide')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This phone is the bridge between the module in the vehicle and the fleet server.'),
            const SizedBox(height: 12),
            const Text(
              '1. Tap “Find module” and choose your FleetPulse module. The app remembers it and '
              'reconnects by itself.',
            ),
            const Text(
              '2. Keep the app running: it works with the screen off. The notification shows the '
              'vehicle state.',
            ),
            const Text('3. No network? Data waits on the phone and in the module and is sent later.'),
            const SizedBox(height: 12),
            Text(
              'Build ${session.appBuild} · ${session.apiUrl.isEmpty ? 'no server set' : session.apiUrl}',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
}

class _UpdateButton extends StatelessWidget {
  const _UpdateButton({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final p = session.updateProgress;
    if (p != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: SizedBox.square(dimension: 30, child: CircularProgressIndicator(value: p, strokeWidth: 3.5)),
      );
    }
    return IconButton(
      tooltip: 'Update to ${session.release!.version}',
      iconSize: 34,
      icon: Icon(Icons.system_update, color: Palette.blue),
      onPressed: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Update to ${session.release!.version}'),
            content: Text(
              [
                if (session.release!.sizeMb > 0) '${session.release!.sizeMb.toStringAsFixed(0)} MB',
                if (session.release!.releaseNotes.isNotEmpty) session.release!.releaseNotes,
              ].join('\n'),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Update')),
            ],
          ),
        );
        if (ok != true) return;
        final err = await session.installUpdate();
        if (err != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
        }
      },
    );
  }
}

class _ModulePanel extends StatelessWidget {
  const _ModulePanel({required this.session});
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
    final info = s.info;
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
                  if (s.moduleName != null)
                    Text(
                      [s.moduleName!, if (s.mtu != null) 'MTU ${s.mtu}'].join(' · '),
                      style: TextStyle(fontSize: 18, color: Palette.text2),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (info != null) ...[
          const SizedBox(height: 10),
          Text('${info.deviceId} · firmware ${info.firmwareVersion}', style: Theme.of(context).textTheme.bodySmall),
        ],
        if (s.error != null) ...[
          const SizedBox(height: 8),
          Text(s.error!, style: TextStyle(fontSize: 15, color: Palette.alarm)),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: s.state == LinkState.scanning ? null : s.scan,
                icon: const Icon(Icons.bluetooth_searching),
                label: Text(s.moduleId == null ? 'Find module' : 'Change module'),
              ),
            ),
            if (s.moduleId != null) ...[
              const SizedBox(width: 12),
              OutlinedButton(onPressed: s.forget, child: const Text('Forget')),
            ],
          ],
        ),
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

class _VehiclePanel extends StatelessWidget {
  const _VehiclePanel({required this.summary});
  final Summary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final gps = s.hasGps() ? s.gps : null;
    String g(double v) => v.toStringAsFixed(2);
    return Panel(
      title: 'Vehicle',
      children: [
        Wrap(
          children: [
            Chip2('Ignition', on: s.ignition),
            Chip2(s.tripState.name.replaceAll('_', ' '), on: s.tripState == TripState.IN_TRIP),
            Chip2(s.calibrated ? 'Calibrated' : 'Not calibrated', on: s.calibrated),
            if (s.demoMode) Chip2('DEMO', on: true, color: Palette.warning),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: BigValue(gps == null ? '—' : (gps.speedMps * 3.6).toStringAsFixed(0), 'km/h')),
            Expanded(child: BigValue(g(s.aPeak), 'peak g', color: s.aPeak >= 1.5 ? Palette.alarm : null)),
            Expanded(
              child: BigValue(
                gps == null ? '—' : '${gps.satellites}',
                gps?.simulated == true ? 'sat (demo)' : 'satellites',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Longitudinal ${g(s.aLongMin)} … ${g(s.aLongMax)} g', style: TextStyle(color: Palette.text2)),
        Text('Lateral ${g(s.aLatMin)} … ${g(s.aLatMax)} g', style: TextStyle(color: Palette.text2)),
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
    title: 'Recent events',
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

class _UploadPanel extends StatelessWidget {
  const _UploadPanel({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final up = session.uploader;
    final last = up.lastSentAtMs == null
        ? 'never'
        : '${((DateTime.now().millisecondsSinceEpoch - up.lastSentAtMs!) / 1000).round()} s ago';
    return Panel(
      title: 'Upload',
      trailing: Chip2(up.online ? 'Online' : 'Offline', on: up.online),
      children: [
        Row(
          children: [
            Expanded(child: BigValue('${session.queued}', 'queued')),
            Expanded(child: BigValue('${up.sent}', 'sent')),
            Expanded(child: BigValue(last, 'last upload')),
          ],
        ),
        if (session.outbox != null) ...[
          const SizedBox(height: 10),
          Text(
            'Module outbox: ${session.outbox!.eventsPending} events, ${session.outbox!.summariesPending} summaries',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (up.lastError != null) Text(up.lastError!, style: TextStyle(fontSize: 15, color: Palette.alarm)),
        if (session.apiUrl.isEmpty) Text('Set the server in ⚙', style: TextStyle(color: Palette.warning)),
      ],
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
    Widget button(String label, Command c) => OutlinedButton(onPressed: () => _run(context, c), child: Text(label));
    return Container(
      decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(20)),
      child: ExpansionTile(
        shape: const Border(),
        title: Text('Developer panel', style: Theme.of(context).textTheme.titleMedium),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        expandedAlignment: Alignment.centerLeft,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              button('Calibrate level', Command(type: CommandType.CMD_CALIBRATE_LEVEL)),
              for (final axis in const ['+X', '-X', '+Y', '-Y'])
                button('Forward $axis', Command(type: CommandType.CMD_CALIBRATE_FORWARD, axis: axis)),
              button('Ignition ON', Command(type: CommandType.CMD_IGNITION_ON)),
              button('Ignition OFF', Command(type: CommandType.CMD_IGNITION_OFF)),
              for (final p in const [1000, 5000])
                button('Summary ${p ~/ 1000} s', Command(type: CommandType.CMD_SET_SUMMARY_PERIOD, periodMs: p)),
              if (demo)
                for (final t in const [EventType.HARSH_BRAKING, EventType.HARSH_CORNERING, EventType.IMPACT])
                  FilledButton.tonal(
                    onPressed: () => _run(context, Command(type: CommandType.CMD_INJECT_EVENT, eventType: t)),
                    child: Text('Inject ${t.name.replaceAll('HARSH_', '')}'),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
