import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../fleet/fleet_feed.dart';
import '../gen/config.dart';
import '../session.dart';
import 'theme.dart';

/// Page 2 — the fleet on the map: terracotta circles, this vehicle larger
/// and brighter; a tap on a marker shows its data, a tap on the map hides it.
class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.session});
  final Session session;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final mine = s.info?.deviceId;
    final vehicles = s.fleet.vehicles.where((v) => v.hasPosition).toList()
      ..sort((a, b) => (a.deviceId == mine ? 1 : 0) - (b.deviceId == mine ? 1 : 0)); // mine on top
    FleetVehicle? selected;
    for (final v in vehicles) {
      if (v.id == _selected) selected = v;
    }
    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: LatLng(dashboard.map.center.lat, dashboard.map.center.lon),
            initialZoom: dashboard.map.zoom.toDouble(),
            maxZoom: dashboard.map.maxZoom.toDouble(),
            onTap: (_, _) => setState(() => _selected = null),
          ),
          children: [
            TileLayer(urlTemplate: dashboard.map.tilesUrl, userAgentPackageName: 'team.starflow.fleetpulse_driver'),
            MarkerLayer(markers: [for (final v in vehicles) _marker(v, v.deviceId == mine, v.id == _selected)]),
            const SimpleAttributionWidget(source: Text('OpenStreetMap contributors')),
          ],
        ),
        if (s.fleet.error != null && s.fleet.vehicles.isEmpty)
          Positioned(
            left: 16,
            right: 16,
            top: 16,
            child: Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text('Fleet unavailable: ${s.fleet.error}', style: TextStyle(color: Palette.alarm)),
              ),
            ),
          ),
        if (s.fleet.vehicles.isNotEmpty) Positioned(left: 16, right: 16, top: 16, child: _FleetCard(session: s)),
        if (selected != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: _VehicleCard(v: selected, mine: selected.deviceId == mine),
          ),
      ],
    );
  }

  Marker _marker(FleetVehicle v, bool mine, bool selected) {
    final size = mine ? 30.0 : 20.0;
    final color = mine ? Palette.alarm : Palette.alarm.withValues(alpha: 0.55);
    return Marker(
      point: LatLng(v.lat!, v.lon!),
      width: size + 12,
      height: size + 12,
      child: GestureDetector(
        onTap: () => setState(() => _selected = v.id),
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: mine || selected ? 3 : 1.5),
              boxShadow: [
                if (mine) BoxShadow(color: Palette.alarm.withValues(alpha: 0.55), blurRadius: 12, spreadRadius: 3),
                if (selected && !mine) BoxShadow(color: Palette.alarm.withValues(alpha: 0.4), blurRadius: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.v, required this.mine});
  final FleetVehicle v;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final speed = v.speedMps == null ? '—' : '${(v.speedMps! * 3.6).toStringAsFixed(0)} km/h';
    final seen = v.lastSeenAt == null ? '—' : '${DateTime.now().difference(v.lastSeenAt!).inSeconds} s ago';
    return Material(
      elevation: 3,
      color: Palette.background,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(color: Palette.alarm, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    mine ? '${v.label} · this vehicle' : v.label,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                ),
                if (v.isSimulated)
                  Text(
                    'SIM',
                    style: TextStyle(color: Palette.text3, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
            Text(v.model, style: TextStyle(fontSize: 16, color: Palette.text2)),
            const SizedBox(height: 8),
            Text(
              '${(v.tripState ?? 'unknown').replaceAll('_', ' ').toLowerCase()} · $speed · '
              '${v.online ? 'online' : 'offline'}',
              style: const TextStyle(fontSize: 18),
            ),
            Text(
              '${v.lat!.toStringAsFixed(5)}, ${v.lon!.toStringAsFixed(5)}${v.gpsSimulated ? ' · demo GPS' : ''}',
              style: TextStyle(fontSize: 15, color: Palette.text2),
            ),
            Text('last data $seen', style: TextStyle(fontSize: 15, color: Palette.text3)),
          ],
        ),
      ),
    );
  }
}

/// The fleet at a glance, floating over the map (as the Fidus map cards).
class _FleetCard extends StatelessWidget {
  const _FleetCard({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final f = session.fleet;
    final online = f.vehicles.where((v) => v.online).length;
    final inTrip = f.vehicles.where((v) => v.online && v.tripState == 'IN_TRIP').length;
    Widget value(String v, String label, {Color? color}) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            v,
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: color ?? Palette.text),
          ),
          Text(label, style: TextStyle(fontSize: 15, color: Palette.text2)),
        ],
      ),
    );
    return Material(
      elevation: 3,
      color: Palette.background,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Row(
          children: [
            value('$online/${f.vehicles.length}', 'online', color: Palette.blue),
            value('$inTrip', 'in trip'),
            value('${f.alerts.length}', 'alerts', color: f.alerts.isEmpty ? null : Palette.alarm),
          ],
        ),
      ),
    );
  }
}
