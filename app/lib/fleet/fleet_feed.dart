import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../gen/config.dart';

/// One vehicle of the fleet as the API lists it (GET /api/v1/vehicles).
class FleetVehicle {
  const FleetVehicle({
    required this.id,
    required this.deviceId,
    required this.isSimulated,
    required this.online,
    this.tripState,
    this.lat,
    this.lon,
    this.speedMps,
    this.gpsSimulated = false,
    this.lastSeenAt,
  });

  factory FleetVehicle.fromJson(Map<String, dynamic> j) {
    final pos = j['position'] as Map<String, dynamic>?;
    return FleetVehicle(
      id: j['id'] as String,
      deviceId: j['device_id'] as String,
      isSimulated: j['is_simulated'] as bool? ?? false,
      online: j['online'] as bool? ?? false,
      tripState: j['trip_state'] as String?,
      lat: (pos?['lat'] as num?)?.toDouble(),
      lon: (pos?['lon'] as num?)?.toDouble(),
      speedMps: (pos?['speed_mps'] as num?)?.toDouble(),
      gpsSimulated: pos?['simulated'] as bool? ?? false,
      lastSeenAt: j['last_seen_at'] == null ? null : DateTime.tryParse(j['last_seen_at'] as String),
    );
  }

  final String id;
  final String deviceId;
  final bool isSimulated;
  final bool online;
  final String? tripState;
  final double? lat;
  final double? lon;
  final double? speedMps;
  final bool gpsSimulated;
  final DateTime? lastSeenAt;

  bool get hasPosition => lat != null && lon != null;
  String get label => isSimulated ? deviceId.toUpperCase() : 'Real module';
}

/// An open alert of the fleet (GET /api/v1/alerts?open=1).
class FleetAlert {
  const FleetAlert({required this.vehicleId, required this.severity, required this.message, this.createdAt});

  factory FleetAlert.fromJson(Map<String, dynamic> j) => FleetAlert(
    vehicleId: j['vehicle_id'] as String? ?? '',
    severity: j['severity'] as String? ?? '',
    message: j['message'] as String? ?? '',
    createdAt: j['created_at'] == null ? null : DateTime.tryParse(j['created_at'] as String),
  );

  final String vehicleId;
  final String severity;
  final String message;
  final DateTime? createdAt;
}

/// Polls the fleet and its open alerts (read-only API, no token).
class FleetFeed {
  FleetFeed(this.client, this.onChange);
  final http.Client client;
  final void Function() onChange;

  List<FleetVehicle> vehicles = const [];
  List<FleetAlert> alerts = const [];
  String? error;
  Timer? _timer;
  String _base = '';

  void start(String baseUrl) {
    _base = baseUrl;
    _timer?.cancel();
    if (_base.isEmpty) return;
    unawaited(poll());
    _timer = Timer.periodic(Duration(milliseconds: gateway.fleet.pollMs), (_) => poll());
  }

  void stop() => _timer?.cancel();

  Future<void> poll() async {
    try {
      final v = await client.get(Uri.parse(_base + dashboard.api.vehiclesPath));
      final a = await client.get(Uri.parse('$_base${dashboard.api.alertsPath}?open=1'));
      if (v.statusCode != 200 || a.statusCode != 200) {
        error = 'HTTP ${v.statusCode}/${a.statusCode}';
      } else {
        vehicles = ((jsonDecode(v.body) as Map<String, dynamic>)['vehicles'] as List)
            .map((e) => FleetVehicle.fromJson(e as Map<String, dynamic>))
            .toList();
        alerts = ((jsonDecode(a.body) as Map<String, dynamic>)['alerts'] as List)
            .map((e) => FleetAlert.fromJson(e as Map<String, dynamic>))
            .toList();
        error = null;
      }
    } on Exception catch (e) {
      error = e.toString();
    }
    onChange();
  }

  FleetVehicle? byDevice(String? deviceId) {
    for (final v in vehicles) {
      if (v.deviceId == deviceId) return v;
    }
    return null;
  }
}
