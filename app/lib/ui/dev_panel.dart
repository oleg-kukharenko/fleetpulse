import 'package:material_ui/material_ui.dart';

import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import '../session.dart';
import 'theme.dart';

/// Developer panel (spec §7.2): commands to the module.
class DevPanel extends StatelessWidget {
  const DevPanel({super.key, required this.session, this.expanded = false});
  final Session session;
  final bool expanded;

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
        initiallyExpanded: expanded,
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
