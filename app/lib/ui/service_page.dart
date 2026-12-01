import 'package:material_ui/material_ui.dart';

import '../health/health_check.dart';
import '../session.dart';
import 'dev_panel.dart';
import 'theme.dart';
import 'widgets.dart';

/// Page 3 — service: app update, module health check, server, module.
class ServicePage extends StatefulWidget {
  const ServicePage({super.key, required this.session, required this.onSettings});
  final Session session;
  final VoidCallback onSettings;

  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  List<CheckResult>? _results;
  bool _running = false;

  Future<void> _check() async {
    setState(() => _running = true);
    final r = await runHealthCheck(widget.session);
    if (mounted) {
      setState(() {
        _results = r;
        _running = false;
      });
    }
  }

  Future<void> _update() async {
    final err = await widget.session.installUpdate();
    if (err != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final r = s.release;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Panel(
          title: 'App update',
          children: [
            Text('Installed build ${s.appBuild}', style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            if (r == null)
              Text('Up to date', style: TextStyle(color: Palette.text2))
            else ...[
              Text(
                'Build ${r.build} available — ${r.version}'
                '${r.sizeMb > 0 ? ' · ${r.sizeMb.toStringAsFixed(0)} MB' : ''}',
                style: TextStyle(fontSize: 18, color: Palette.blue, fontWeight: FontWeight.w600),
              ),
              if (r.releaseNotes.isNotEmpty) Text(r.releaseNotes, style: TextStyle(color: Palette.text2)),
            ],
            const SizedBox(height: 14),
            if (s.updateProgress != null)
              LinearProgressIndicator(value: s.updateProgress, minHeight: 8)
            else
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: r == null ? null : _update,
                      icon: const Icon(Icons.system_update),
                      label: const Text('Update'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(onPressed: s.checkForUpdate, child: const Text('Check')),
                ],
              ),
          ],
        ),
        Panel(
          title: 'Module health check',
          children: [
            FilledButton.icon(
              onPressed: _running ? null : _check,
              icon: _running
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.health_and_safety_outlined),
              label: Text(_running ? 'Checking…' : 'Run health check'),
            ),
            if (_results != null) ...[const SizedBox(height: 12), for (final c in _results!) _row(c)],
          ],
        ),
        Panel(
          title: 'Module',
          children: [
            if (s.info != null) ...[
              Text(s.info!.deviceId, style: const TextStyle(fontSize: 18)),
              Text(
                'Firmware ${s.info!.firmwareVersion} · built ${s.info!.buildDate}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
            ] else
              Text('Not connected', style: TextStyle(color: Palette.text3)),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: s.scan, child: const Text('Change module')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(onPressed: s.forget, child: const Text('Forget')),
                ),
              ],
            ),
          ],
        ),
        if (s.state == LinkState.connected) ...[DevPanel(session: s), const SizedBox(height: 14)],
        Panel(
          title: 'Server',
          children: [
            Text(s.apiUrl.isEmpty ? 'Not set' : s.apiUrl, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: widget.onSettings,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Server settings'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _row(CheckResult c) {
    final (icon, color) = switch (c.state) {
      CheckState.ok => (Icons.check_circle, Palette.blue),
      CheckState.warn => (Icons.error_outline, Palette.warning),
      CheckState.fail => (Icons.cancel, Palette.alarm),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                Text(c.detail, style: TextStyle(fontSize: 15, color: Palette.text2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
