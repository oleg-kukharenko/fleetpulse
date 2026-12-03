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
    this.name = '',
    this.plate,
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
      name: j['name'] as String? ?? '',
      plate: j['license_plate'] as String?,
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
  final String name; // make and model from the fleet registry
  final String? plate; // registration plate
  final String? tripState;
  final double? lat;
  final double? lon;
  final double? speedMps;
  final bool gpsSimulated;
  final DateTime? lastSeenAt;

  bool get hasPosition => lat != null && lon != null;

  /// The registration plate, else the module's id.
  String get label => plate ?? deviceId;

  /// Make and model, else the module's id.
  String get model => plate == null ? deviceId : name;
}

/// An open alert of the fleet (GET /api/v1/alerts?open=1), with the texts of
/// its rule (backend.yaml).
class FleetAlert {
  const FleetAlert({
    required this.id,
    required this.vehicleId,
    required this.deviceId,
    required this.isSimulated,
    this.plate,
    required this.rule,
    required this.severity,
    required this.message,
    this.title = '',
    this.description = '',
    this.recommendation = '',
    this.createdAt,
  });

  factory FleetAlert.fromJson(Map<String, dynamic> j) => FleetAlert(
    id: j['id'] as String? ?? '',
    vehicleId: j['vehicle_id'] as String? ?? '',
    deviceId: j['device_id'] as String? ?? '',
    isSimulated: j['is_simulated'] as bool? ?? false,
    plate: j['license_plate'] as String?,
    rule: j['rule'] as String? ?? '',
    severity: j['severity'] as String? ?? '',
    message: j['message'] as String? ?? '',
    title: j['title'] as String? ?? '',
    description: j['description'] as String? ?? '',
    recommendation: j['recommendation'] as String? ?? '',
    createdAt: j['created_at'] == null ? null : DateTime.tryParse(j['created_at'] as String),
  );

  final String id;
  final String vehicleId;
  final String deviceId;
  final bool isSimulated;
  final String? plate;
  final String rule;
  final String severity;
  final String message; // the conclusion, with the numbers
  final String title;
  final String description;
  final String recommendation;
  final DateTime? createdAt;

  String get vehicleLabel => plate ?? deviceId;
}

/// A prediction of the server (GET /api/v1/insights, spec §8.6.2).
class FleetInsight {
  const FleetInsight({
    required this.vehicleId,
    required this.kind,
    required this.severity,
    required this.message,
    required this.value,
    this.details = const {},
  });

  factory FleetInsight.fromJson(Map<String, dynamic> j) => FleetInsight(
    vehicleId: j['vehicle_id'] as String? ?? '',
    kind: j['kind'] as String? ?? '',
    severity: j['severity'] as String? ?? '',
    message: j['message'] as String? ?? '',
    value: (j['value'] as num? ?? 0).toDouble(),
    details: (j['details'] as Map<String, dynamic>?) ?? const {},
  );

  final String vehicleId;
  final String kind; // risk_trend | incident_risk | anomaly
  final String severity;
  final String message;
  final double value;
  final Map<String, dynamic> details;
}

/// Polls the fleet and its open alerts; acknowledges with the gateway token.
class FleetFeed {
  FleetFeed(this.client, this.onChange, this.token);
  final http.Client client;
  final void Function() onChange;
  String Function() token; // the gateway token of the settings

  List<FleetVehicle> vehicles = const [];
  List<FleetAlert> alerts = const [];
  List<FleetInsight> insights = const [];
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
      final i = await client.get(Uri.parse(_base + gateway.api.insightsPath));
      if (v.statusCode != 200 || a.statusCode != 200) {
        error = 'HTTP ${v.statusCode}/${a.statusCode}';
      } else {
        if (i.statusCode == 200) {
          insights = ((jsonDecode(i.body) as Map<String, dynamic>)['insights'] as List)
              .map((e) => FleetInsight.fromJson(e as Map<String, dynamic>))
              .toList();
        }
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

  /// Acknowledge an alert; null on success, else the reason.
  Future<String?> ack(String id) async {
    try {
      final r = await client.post(
        Uri.parse('$_base${dashboard.api.alertsPath}/$id/ack'),
        headers: {'Authorization': 'Bearer ${token()}'},
      );
      if (r.statusCode != 200) return 'HTTP ${r.statusCode}';
      alerts = alerts.where((a) => a.id != id).toList();
      onChange();
      return null;
    } on Exception catch (e) {
      return e.toString();
    }
  }

  List<FleetInsight> insightsOf(String? vehicleId) => insights.where((i) => i.vehicleId == vehicleId).toList();

  FleetVehicle? byDevice(String? deviceId) {
    for (final v in vehicles) {
      if (v.deviceId == deviceId) return v;
    }
    return null;
  }
}
