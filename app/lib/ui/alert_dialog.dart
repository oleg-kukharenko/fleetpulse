import 'package:material_ui/material_ui.dart';

import '../fleet/fleet_feed.dart';
import '../session.dart';
import 'theme.dart';

Color severityColor(String s) => switch (s) {
  'CRITICAL' => Palette.alarm,
  'WARN' => Palette.warning,
  _ => Palette.blue,
};

/// An alert opened: what happened (conclusion, with the numbers), what it
/// means, what to do — the texts of its rule in backend.yaml.
Future<void> showAlert(BuildContext context, Session session, FleetAlert a) => showDialog<void>(
  context: context,
  builder: (ctx) {
    final c = severityColor(a.severity);
    Widget section(String title, String text) => text.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.text3),
                ),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(fontSize: 17)),
              ],
            ),
          );
    return AlertDialog(
      titlePadding: EdgeInsets.zero,
      title: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.12),
          border: Border(left: BorderSide(color: c, width: 6)),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: c, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.title.isEmpty ? a.rule : a.title,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${a.severity} · ${a.vehicleLabel}'
                    '${a.createdAt == null ? '' : ' · ${TimeOfDay.fromDateTime(a.createdAt!.toLocal()).format(ctx)}'}',
                    style: TextStyle(fontSize: 14, color: Palette.text2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            section('CONCLUSION', a.message),
            section('WHAT IT MEANS', a.description),
            section('RECOMMENDATION', a.recommendation),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        FilledButton(
          onPressed: () async {
            final err = await session.fleet.ack(a.id);
            if (ctx.mounted) Navigator.pop(ctx);
            if (err != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Acknowledge failed: $err')));
            }
          },
          child: const Text('Acknowledge'),
        ),
      ],
    );
  },
);

/// The header indicator: blinks while alerts are open; red with a critical one.
class AlertBeacon extends StatefulWidget {
  const AlertBeacon({super.key, required this.count, required this.critical, required this.onTap});
  final int count;
  final bool critical;
  final VoidCallback onTap;

  @override
  State<AlertBeacon> createState() => _AlertBeaconState();
}

class _AlertBeaconState extends State<AlertBeacon> with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 650))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count == 0) return const SizedBox.shrink();
    final c = widget.critical ? Palette.alarm : Palette.warning;
    return GestureDetector(
      onTap: widget.onTap,
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.25, end: 1).animate(_blink),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          // an outline pill, as the Fidus "On" button
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.withValues(alpha: 0.55), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber_rounded, color: c, size: 26),
              const SizedBox(width: 6),
              Text(
                '${widget.count}',
                style: TextStyle(color: c, fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
