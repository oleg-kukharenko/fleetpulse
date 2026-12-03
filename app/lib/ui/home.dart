import 'package:material_ui/material_ui.dart';

import '../session.dart';
import 'account_page.dart';
import 'alert_dialog.dart';
import 'analytics_page.dart';
import 'logo.dart';
import 'map_page.dart';
import 'monitor_page.dart';
import 'service_page.dart';
import 'theme.dart';

/// The app shell: logo header with alerts, info and the account, four pages —
/// Monitor, Map, Analytics, Service — behind a bottom navigation bar.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.session});
  final Session session;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _page = 0;

  Session get session => widget.session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => !session.started
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : session.account == null
          ? AccountPage(session: session, firstStart: true)
          : Scaffold(
              appBar: AppBar(
                toolbarHeight: 96,
                titleSpacing: 18,
                title: const FleetPulseLogo(size: 60),
                shape: Border(bottom: BorderSide(color: Palette.line)),
                actions: [
                  AlertBeacon(
                    count: session.fleet.alerts.length,
                    critical: session.fleet.alerts.any((a) => a.severity == 'CRITICAL'),
                    onTap: () => setState(() => _page = 2),
                  ),
                  if (session.release != null)
                    IconButton(
                      tooltip: 'Update available',
                      iconSize: 32,
                      icon: Badge(child: Icon(Icons.system_update, color: Palette.blue)),
                      onPressed: () => setState(() => _page = 3),
                    ),
                  IconButton(
                    tooltip: 'About',
                    iconSize: 32,
                    icon: Icon(Icons.info_outline, color: Palette.text),
                    onPressed: () => _about(context),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, right: 12),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () =>
                          Navigator.of(context)
                              .push(MaterialPageRoute<void>(builder: (_) => AccountPage(session: session))),
                      child: Tooltip(
                        message: session.account?.name ?? 'Account',
                        child: DriverAvatar(session: session, radius: 22),
                      ),
                    ),
                  ),
                ],
              ),
              body: IndexedStack(
                index: _page,
                children: [
                  MonitorPage(session: session),
                  MapPage(session: session),
                  AnalyticsPage(session: session),
                  ServicePage(session: session, onSettings: () => _settings(context)),
                ],
              ),
              bottomNavigationBar: NavigationBar(
                selectedIndex: _page,
                onDestinationSelected: (i) => setState(() => _page = i),
                destinations: [
                  const NavigationDestination(icon: Icon(Icons.speed), label: 'Monitor'),
                  const NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Map'),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: session.fleet.alerts.isNotEmpty,
                      label: Text('${session.fleet.alerts.length}'),
                      child: const Icon(Icons.insights),
                    ),
                    label: 'Analytics',
                  ),
                  NavigationDestination(
                    icon: Badge(isLabelVisible: session.release != null, child: const Icon(Icons.build_outlined)),
                    label: 'Service',
                  ),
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
            const Text('This phone links the FleetPulse module in the vehicle with the fleet server.'),
            const SizedBox(height: 12),
            const Text('Monitor — this vehicle: module status, trip, acceleration, vehicle bus, warnings, events.'),
            const Text('Map — the whole fleet; tap a marker for its data.'),
            const Text('Analytics — predictions for this vehicle and the fleet\'s open alerts.'),
            const Text('Service — app update, module health check, server settings.'),
            const Text('Your initials (top right) — your account: phone, name and photo.'),
            const SizedBox(height: 12),
            const Text(
              'Keep the app running: it works with the screen off. No network? Data waits on the '
              'phone and in the module and is sent later.',
            ),
            const SizedBox(height: 12),
            Text('Build ${session.appBuild}', style: Theme.of(ctx).textTheme.bodySmall),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
}
