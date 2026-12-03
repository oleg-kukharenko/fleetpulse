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

  Future<void> _checkUpdate() async {
    final status = await widget.session.checkForUpdate();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(status)));
  }

  Future<void> _update() async {
    final err = await widget.session.installUpdate();
    if (err != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final r = s.release;
    // One screen, no scrolling: the health check takes the room that is left.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            children: [
              Row(
                children: [
                  Icon(Icons.system_update, color: r == null ? Palette.text3 : Palette.blue, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r == null ? 'App up to date' : 'Update ${r.version} (build ${r.build})',
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Installed build ${s.appBuild}${r != null && r.sizeMb > 0 ? ' · ${r.sizeMb.toStringAsFixed(0)} MB' : ''}',
                          style: TextStyle(fontSize: 15, color: Palette.text2),
                        ),
                      ],
                    ),
                  ),
                  if (s.updateProgress != null)
                    SizedBox.square(
                      dimension: 34,
                      child: CircularProgressIndicator(value: s.updateProgress, strokeWidth: 4),
                    )
                  else if (r != null)
                    FilledButton(onPressed: _update, child: const Text('Update'))
                  else
                    OutlinedButton(onPressed: _checkUpdate, child: const Text('Check')),
                ],
              ),
            ],
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Module health', style: Theme.of(context).textTheme.titleMedium)),
                      FilledButton.icon(
                        onPressed: _running ? null : _check,
                        icon: _running
                            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : const Icon(Icons.health_and_safety_outlined),
                        label: Text(_running ? 'Checking' : 'Run'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _results == null
                        ? Center(
                            child: Text(
                              'Run the check: link, commands, IMU, calibration, GPS, outbox, clock, server',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Palette.text3),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (_, c) {
                              final rows = (_results!.length / 2).ceil();
                              return GridView.count(
                                physics: const NeverScrollableScrollPhysics(),
                                crossAxisCount: 2,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 10,
                                childAspectRatio: (c.maxWidth / 2) / (c.maxHeight / rows - 4),
                                children: [for (final x in _results!) _row(x)],
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _module(context),
                  icon: const Icon(Icons.sensors),
                  label: const Text('Module'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.onSettings,
                  icon: const Icon(Icons.dns_outlined),
                  label: const Text('Server'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: s.state == LinkState.connected ? () => _developer(context) : null,
                  icon: const Icon(Icons.tune),
                  label: const Text('Dev'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _module(BuildContext context) {
    final s = widget.session;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Module'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.info?.deviceId ?? 'Not connected', style: const TextStyle(fontSize: 18)),
            if (s.info != null)
              Text(
                'Firmware ${s.info!.firmwareVersion}\nBuilt ${s.info!.buildDate}',
                style: TextStyle(color: Palette.text2),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              s.forget();
            },
            child: const Text('Forget'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              s.scan();
            },
            child: const Text('Change'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _developer(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DevPanel(session: widget.session, expanded: true),
      ),
    ),
  );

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
