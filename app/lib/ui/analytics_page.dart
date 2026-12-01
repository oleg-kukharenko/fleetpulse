import 'package:material_ui/material_ui.dart';

import '../fleet/fleet_feed.dart';
import '../session.dart';
import 'alert_dialog.dart';
import 'theme.dart';

/// Page 3 — analytics computed on the VPS by the rule engine: predictions
/// for this vehicle and the open alerts (this vehicle first). One screen:
/// the alert list shows what fits and counts the rest.
class AnalyticsPage extends StatelessWidget {
  const AnalyticsPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final feed = session.fleet;
    final me = feed.byDevice(session.info?.deviceId);
    final mine = feed.insightsOf(me?.id);
    FleetInsight? kind(String k) {
      for (final i in mine) {
        if (i.kind == k) return i;
      }
      return null;
    }

    final alerts = [
      ...feed.alerts.where((a) => a.vehicleId == me?.id),
      ...feed.alerts.where((a) => a.vehicleId != me?.id && a.severity == 'CRITICAL'),
      ...feed.alerts.where((a) => a.vehicleId != me?.id && a.severity != 'CRITICAL'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            me == null ? 'Predictions' : 'Predictions · ${me.label}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _PredictionCard(insight: kind('incident_risk'), title: 'Incident risk', levelKey: 'level'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PredictionCard(insight: kind('risk_trend'), title: 'Risk trend'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PredictionCard(insight: kind('anomaly'), title: 'Vs fleet'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _ForecastLine(insight: kind('incident_risk')),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('Alerts', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Text(
                '${alerts.length} open · rule engine on the server',
                style: TextStyle(fontSize: 14, color: Palette.text3),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                const rowH = 62.0;
                final fit = (c.maxHeight / rowH).floor();
                final shown = alerts.length > fit ? fit - 1 : alerts.length;
                if (alerts.isEmpty) {
                  return Center(
                    child: Text('No open alerts', style: TextStyle(fontSize: 18, color: Palette.text3)),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final a in alerts.take(shown.clamp(0, alerts.length)))
                      _AlertRow(alert: a, mine: a.vehicleId == me?.id, onTap: () => showAlert(context, session, a)),
                    if (shown < alerts.length)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '+${alerts.length - shown} more on the fleet dashboard',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, color: Palette.text3),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PredictionCard extends StatelessWidget {
  const _PredictionCard({required this.insight, required this.title, this.levelKey});
  final FleetInsight? insight;
  final String title;
  final String? levelKey;

  @override
  Widget build(BuildContext context) {
    final i = insight;
    final c = i == null ? Palette.text3 : severityColor(i.severity);
    final value = i == null
        ? '—'
        : levelKey != null
        ? '${i.details[levelKey] ?? '—'}'
        : i.kind == 'risk_trend'
        ? (i.severity == 'WARN' ? 'RISING' : (i.value > 0 && i.value <= 0.67 ? 'FALLING' : 'STABLE'))
        : '${i.value.toStringAsFixed(1)}×';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: c, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 14, color: Palette.text2)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastLine extends StatelessWidget {
  const _ForecastLine({required this.insight});
  final FleetInsight? insight;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        Icon(Icons.insights, color: Palette.blue, size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            insight?.message ?? 'Waiting for the server: predictions need some driving data',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
        ),
      ],
    ),
  );
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.alert, required this.mine, required this.onTap});
  final FleetAlert alert;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = severityColor(alert.severity);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: mine ? c.withValues(alpha: 0.12) : Palette.tile,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c, width: 4)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        alert.title.isEmpty ? alert.rule : alert.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${alert.vehicleLabel}${mine ? ' · this vehicle' : ''} · ${alert.message}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: Palette.text2),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: Palette.text3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
