// This is a generated file - do not edit.
//
// Generated from fleetpulse/v1/fleetpulse.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use eventTypeDescriptor instead')
const EventType$json = {
  '1': 'EventType',
  '2': [
    {'1': 'EVENT_TYPE_UNSPECIFIED', '2': 0},
    {'1': 'HARSH_BRAKING', '2': 1},
    {'1': 'HARSH_ACCEL', '2': 2},
    {'1': 'HARSH_CORNERING', '2': 3},
    {'1': 'OVERREV', '2': 4},
    {'1': 'IMPACT', '2': 5},
    {'1': 'IGNITION_ON', '2': 10},
    {'1': 'IGNITION_OFF', '2': 11},
    {'1': 'TRIP_START', '2': 20},
    {'1': 'TRIP_END', '2': 21},
    {'1': 'CALIBRATED', '2': 30},
    {'1': 'CALIBRATION_FAILED', '2': 31},
    {'1': 'DEVICE_BOOT', '2': 40},
  ],
};

/// Descriptor for `EventType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List eventTypeDescriptor = $convert.base64Decode(
    'CglFdmVudFR5cGUSGgoWRVZFTlRfVFlQRV9VTlNQRUNJRklFRBAAEhEKDUhBUlNIX0JSQUtJTk'
    'cQARIPCgtIQVJTSF9BQ0NFTBACEhMKD0hBUlNIX0NPUk5FUklORxADEgsKB09WRVJSRVYQBBIK'
    'CgZJTVBBQ1QQBRIPCgtJR05JVElPTl9PThAKEhAKDElHTklUSU9OX09GRhALEg4KClRSSVBfU1'
    'RBUlQQFBIMCghUUklQX0VORBAVEg4KCkNBTElCUkFURUQQHhIWChJDQUxJQlJBVElPTl9GQUlM'
    'RUQQHxIPCgtERVZJQ0VfQk9PVBAo');

@$core.Deprecated('Use severityDescriptor instead')
const Severity$json = {
  '1': 'Severity',
  '2': [
    {'1': 'SEVERITY_UNSPECIFIED', '2': 0},
    {'1': 'INFO', '2': 1},
    {'1': 'WARN', '2': 2},
    {'1': 'CRITICAL', '2': 3},
  ],
};

/// Descriptor for `Severity`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List severityDescriptor = $convert.base64Decode(
    'CghTZXZlcml0eRIYChRTRVZFUklUWV9VTlNQRUNJRklFRBAAEggKBElORk8QARIICgRXQVJOEA'
    'ISDAoIQ1JJVElDQUwQAw==');

@$core.Deprecated('Use axisDescriptor instead')
const Axis$json = {
  '1': 'Axis',
  '2': [
    {'1': 'AXIS_UNSPECIFIED', '2': 0},
    {'1': 'LONGITUDINAL', '2': 1},
    {'1': 'LATERAL', '2': 2},
    {'1': 'MAGNITUDE', '2': 3},
  ],
};

/// Descriptor for `Axis`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List axisDescriptor = $convert.base64Decode(
    'CgRBeGlzEhQKEEFYSVNfVU5TUEVDSUZJRUQQABIQCgxMT05HSVRVRElOQUwQARILCgdMQVRFUk'
    'FMEAISDQoJTUFHTklUVURFEAM=');

@$core.Deprecated('Use tripStateDescriptor instead')
const TripState$json = {
  '1': 'TripState',
  '2': [
    {'1': 'TRIP_STATE_UNSPECIFIED', '2': 0},
    {'1': 'IDLE', '2': 1},
    {'1': 'ARMED', '2': 2},
    {'1': 'IN_TRIP', '2': 3},
    {'1': 'STOPPING', '2': 4},
  ],
};

/// Descriptor for `TripState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List tripStateDescriptor = $convert.base64Decode(
    'CglUcmlwU3RhdGUSGgoWVFJJUF9TVEFURV9VTlNQRUNJRklFRBAAEggKBElETEUQARIJCgVBUk'
    '1FRBACEgsKB0lOX1RSSVAQAxIMCghTVE9QUElORxAE');

@$core.Deprecated('Use commandTypeDescriptor instead')
const CommandType$json = {
  '1': 'CommandType',
  '2': [
    {'1': 'CMD_UNSPECIFIED', '2': 0},
    {'1': 'CMD_TIME_SYNC', '2': 1},
    {'1': 'CMD_ACK', '2': 2},
    {'1': 'CMD_CALIBRATE_LEVEL', '2': 3},
    {'1': 'CMD_CALIBRATE_FORWARD', '2': 4},
    {'1': 'CMD_IGNITION_ON', '2': 5},
    {'1': 'CMD_IGNITION_OFF', '2': 6},
    {'1': 'CMD_INJECT_EVENT', '2': 7},
    {'1': 'CMD_SET_SUMMARY_PERIOD', '2': 8},
    {'1': 'CMD_SET_DRIVER', '2': 9},
    {'1': 'CMD_SET_THRESHOLDS', '2': 10},
    {'1': 'CMD_SET_GPS_RATE', '2': 11},
    {'1': 'CMD_SET_VEHICLE_BUS', '2': 12},
  ],
};

/// Descriptor for `CommandType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List commandTypeDescriptor = $convert.base64Decode(
    'CgtDb21tYW5kVHlwZRITCg9DTURfVU5TUEVDSUZJRUQQABIRCg1DTURfVElNRV9TWU5DEAESCw'
    'oHQ01EX0FDSxACEhcKE0NNRF9DQUxJQlJBVEVfTEVWRUwQAxIZChVDTURfQ0FMSUJSQVRFX0ZP'
    'UldBUkQQBBITCg9DTURfSUdOSVRJT05fT04QBRIUChBDTURfSUdOSVRJT05fT0ZGEAYSFAoQQ0'
    '1EX0lOSkVDVF9FVkVOVBAHEhoKFkNNRF9TRVRfU1VNTUFSWV9QRVJJT0QQCBISCg5DTURfU0VU'
    'X0RSSVZFUhAJEhYKEkNNRF9TRVRfVEhSRVNIT0xEUxAKEhQKEENNRF9TRVRfR1BTX1JBVEUQCx'
    'IXChNDTURfU0VUX1ZFSElDTEVfQlVTEAw=');

@$core.Deprecated('Use vehicleBusDescriptor instead')
const VehicleBus$json = {
  '1': 'VehicleBus',
  '2': [
    {'1': 'VEHICLE_BUS_UNSPECIFIED', '2': 0},
    {'1': 'J1939', '2': 1},
    {'1': 'OBD2', '2': 2},
  ],
};

/// Descriptor for `VehicleBus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List vehicleBusDescriptor = $convert.base64Decode(
    'CgpWZWhpY2xlQnVzEhsKF1ZFSElDTEVfQlVTX1VOU1BFQ0lGSUVEEAASCQoFSjE5MzkQARIICg'
    'RPQkQyEAI=');

@$core.Deprecated('Use commandErrorDescriptor instead')
const CommandError$json = {
  '1': 'CommandError',
  '2': [
    {'1': 'COMMAND_ERROR_UNSPECIFIED', '2': 0},
    {'1': 'MALFORMED', '2': 1},
    {'1': 'UNSUPPORTED', '2': 2},
    {'1': 'INVALID_ARGUMENT', '2': 3},
    {'1': 'NOT_ALLOWED', '2': 4},
  ],
};

/// Descriptor for `CommandError`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List commandErrorDescriptor = $convert.base64Decode(
    'CgxDb21tYW5kRXJyb3ISHQoZQ09NTUFORF9FUlJPUl9VTlNQRUNJRklFRBAAEg0KCU1BTEZPUk'
    '1FRBABEg8KC1VOU1VQUE9SVEVEEAISFAoQSU5WQUxJRF9BUkdVTUVOVBADEg8KC05PVF9BTExP'
    'V0VEEAQ=');

@$core.Deprecated('Use gpsFixDescriptor instead')
const GpsFix$json = {
  '1': 'GpsFix',
  '2': [
    {'1': 'lat', '3': 1, '4': 1, '5': 1, '10': 'lat'},
    {'1': 'lon', '3': 2, '4': 1, '5': 1, '10': 'lon'},
    {'1': 'alt_m', '3': 3, '4': 1, '5': 2, '10': 'altM'},
    {'1': 'speed_mps', '3': 4, '4': 1, '5': 2, '10': 'speedMps'},
    {'1': 'heading_deg', '3': 5, '4': 1, '5': 2, '10': 'headingDeg'},
    {'1': 'satellites', '3': 6, '4': 1, '5': 13, '10': 'satellites'},
    {'1': 'hdop', '3': 7, '4': 1, '5': 2, '10': 'hdop'},
    {'1': 'simulated', '3': 8, '4': 1, '5': 8, '10': 'simulated'},
  ],
};

/// Descriptor for `GpsFix`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List gpsFixDescriptor = $convert.base64Decode(
    'CgZHcHNGaXgSEAoDbGF0GAEgASgBUgNsYXQSEAoDbG9uGAIgASgBUgNsb24SEwoFYWx0X20YAy'
    'ABKAJSBGFsdE0SGwoJc3BlZWRfbXBzGAQgASgCUghzcGVlZE1wcxIfCgtoZWFkaW5nX2RlZxgF'
    'IAEoAlIKaGVhZGluZ0RlZxIeCgpzYXRlbGxpdGVzGAYgASgNUgpzYXRlbGxpdGVzEhIKBGhkb3'
    'AYByABKAJSBGhkb3ASHAoJc2ltdWxhdGVkGAggASgIUglzaW11bGF0ZWQ=');

@$core.Deprecated('Use vehicleDataDescriptor instead')
const VehicleData$json = {
  '1': 'VehicleData',
  '2': [
    {
      '1': 'bus',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.VehicleBus',
      '10': 'bus'
    },
    {
      '1': 'engine_rpm',
      '3': 3,
      '4': 1,
      '5': 2,
      '9': 0,
      '10': 'engineRpm',
      '17': true
    },
    {
      '1': 'speed_kmh',
      '3': 4,
      '4': 1,
      '5': 2,
      '9': 1,
      '10': 'speedKmh',
      '17': true
    },
    {
      '1': 'coolant_c',
      '3': 5,
      '4': 1,
      '5': 2,
      '9': 2,
      '10': 'coolantC',
      '17': true
    },
    {
      '1': 'fuel_rate_lph',
      '3': 6,
      '4': 1,
      '5': 2,
      '9': 3,
      '10': 'fuelRateLph',
      '17': true
    },
    {
      '1': 'engine_hours',
      '3': 7,
      '4': 1,
      '5': 2,
      '9': 4,
      '10': 'engineHours',
      '17': true
    },
    {
      '1': 'fuel_used_l',
      '3': 8,
      '4': 1,
      '5': 2,
      '9': 5,
      '10': 'fuelUsedL',
      '17': true
    },
    {
      '1': 'odometer_km',
      '3': 9,
      '4': 1,
      '5': 2,
      '9': 6,
      '10': 'odometerKm',
      '17': true
    },
    {'1': 'frames_per_s', '3': 10, '4': 1, '5': 13, '10': 'framesPerS'},
    {'1': 'rx_errors', '3': 11, '4': 1, '5': 13, '10': 'rxErrors'},
    {'1': 'listen_only', '3': 12, '4': 1, '5': 8, '10': 'listenOnly'},
    {'1': 'vin', '3': 13, '4': 1, '5': 9, '10': 'vin'},
    {'1': 'active_dtcs', '3': 14, '4': 1, '5': 13, '10': 'activeDtcs'},
    {'1': 'dm1_lamps', '3': 15, '4': 1, '5': 13, '10': 'dm1Lamps'},
    {
      '1': 'fuel_level_pct',
      '3': 16,
      '4': 1,
      '5': 2,
      '9': 7,
      '10': 'fuelLevelPct',
      '17': true
    },
  ],
  '8': [
    {'1': '_engine_rpm'},
    {'1': '_speed_kmh'},
    {'1': '_coolant_c'},
    {'1': '_fuel_rate_lph'},
    {'1': '_engine_hours'},
    {'1': '_fuel_used_l'},
    {'1': '_odometer_km'},
    {'1': '_fuel_level_pct'},
  ],
  '9': [
    {'1': 2, '2': 3},
  ],
  '10': ['age_ms'],
};

/// Descriptor for `VehicleData`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List vehicleDataDescriptor = $convert.base64Decode(
    'CgtWZWhpY2xlRGF0YRIrCgNidXMYASABKA4yGS5mbGVldHB1bHNlLnYxLlZlaGljbGVCdXNSA2'
    'J1cxIiCgplbmdpbmVfcnBtGAMgASgCSABSCWVuZ2luZVJwbYgBARIgCglzcGVlZF9rbWgYBCAB'
    'KAJIAVIIc3BlZWRLbWiIAQESIAoJY29vbGFudF9jGAUgASgCSAJSCGNvb2xhbnRDiAEBEicKDW'
    'Z1ZWxfcmF0ZV9scGgYBiABKAJIA1ILZnVlbFJhdGVMcGiIAQESJgoMZW5naW5lX2hvdXJzGAcg'
    'ASgCSARSC2VuZ2luZUhvdXJziAEBEiMKC2Z1ZWxfdXNlZF9sGAggASgCSAVSCWZ1ZWxVc2VkTI'
    'gBARIkCgtvZG9tZXRlcl9rbRgJIAEoAkgGUgpvZG9tZXRlckttiAEBEiAKDGZyYW1lc19wZXJf'
    'cxgKIAEoDVIKZnJhbWVzUGVyUxIbCglyeF9lcnJvcnMYCyABKA1SCHJ4RXJyb3JzEh8KC2xpc3'
    'Rlbl9vbmx5GAwgASgIUgpsaXN0ZW5Pbmx5EhAKA3ZpbhgNIAEoCVIDdmluEh8KC2FjdGl2ZV9k'
    'dGNzGA4gASgNUgphY3RpdmVEdGNzEhsKCWRtMV9sYW1wcxgPIAEoDVIIZG0xTGFtcHMSKQoOZn'
    'VlbF9sZXZlbF9wY3QYECABKAJIB1IMZnVlbExldmVsUGN0iAEBQg0KC19lbmdpbmVfcnBtQgwK'
    'Cl9zcGVlZF9rbWhCDAoKX2Nvb2xhbnRfY0IQCg5fZnVlbF9yYXRlX2xwaEIPCg1fZW5naW5lX2'
    'hvdXJzQg4KDF9mdWVsX3VzZWRfbEIOCgxfb2RvbWV0ZXJfa21CEQoPX2Z1ZWxfbGV2ZWxfcGN0'
    'SgQIAhADUgZhZ2VfbXM=');

@$core.Deprecated('Use adapterControlDescriptor instead')
const AdapterControl$json = {
  '1': 'AdapterControl',
  '2': [
    {
      '1': 'bus',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.VehicleBus',
      '10': 'bus'
    },
  ],
};

/// Descriptor for `AdapterControl`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List adapterControlDescriptor = $convert.base64Decode(
    'Cg5BZGFwdGVyQ29udHJvbBIrCgNidXMYASABKA4yGS5mbGVldHB1bHNlLnYxLlZlaGljbGVCdX'
    'NSA2J1cw==');

@$core.Deprecated('Use summaryDescriptor instead')
const Summary$json = {
  '1': 'Summary',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 13, '10': 'seq'},
    {'1': 'uptime_ms', '3': 2, '4': 1, '5': 4, '10': 'uptimeMs'},
    {'1': 'window_ms', '3': 3, '4': 1, '5': 13, '10': 'windowMs'},
    {'1': 'a_long_mean', '3': 4, '4': 1, '5': 2, '10': 'aLongMean'},
    {'1': 'a_long_min', '3': 5, '4': 1, '5': 2, '10': 'aLongMin'},
    {'1': 'a_long_max', '3': 6, '4': 1, '5': 2, '10': 'aLongMax'},
    {'1': 'a_lat_mean', '3': 7, '4': 1, '5': 2, '10': 'aLatMean'},
    {'1': 'a_lat_min', '3': 8, '4': 1, '5': 2, '10': 'aLatMin'},
    {'1': 'a_lat_max', '3': 9, '4': 1, '5': 2, '10': 'aLatMax'},
    {'1': 'a_peak', '3': 10, '4': 1, '5': 2, '10': 'aPeak'},
    {'1': 'yaw_rate_dps', '3': 11, '4': 1, '5': 2, '10': 'yawRateDps'},
    {'1': 'samples', '3': 12, '4': 1, '5': 13, '10': 'samples'},
    {
      '1': 'gps',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.fleetpulse.v1.GpsFix',
      '10': 'gps'
    },
    {'1': 'ignition', '3': 14, '4': 1, '5': 8, '10': 'ignition'},
    {
      '1': 'trip_state',
      '3': 15,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.TripState',
      '10': 'tripState'
    },
    {'1': 'trip_seq', '3': 16, '4': 1, '5': 13, '10': 'tripSeq'},
    {'1': 'calibrated', '3': 17, '4': 1, '5': 8, '10': 'calibrated'},
    {'1': 'demo_mode', '3': 18, '4': 1, '5': 8, '10': 'demoMode'},
    {'1': 'battery_mv', '3': 19, '4': 1, '5': 13, '10': 'batteryMv'},
    {'1': 'outbox_pending', '3': 20, '4': 1, '5': 13, '10': 'outboxPending'},
    {'1': 'boot_id', '3': 21, '4': 1, '5': 13, '10': 'bootId'},
    {
      '1': 'vehicle',
      '3': 22,
      '4': 1,
      '5': 11,
      '6': '.fleetpulse.v1.VehicleData',
      '10': 'vehicle'
    },
  ],
};

/// Descriptor for `Summary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List summaryDescriptor = $convert.base64Decode(
    'CgdTdW1tYXJ5EhAKA3NlcRgBIAEoDVIDc2VxEhsKCXVwdGltZV9tcxgCIAEoBFIIdXB0aW1lTX'
    'MSGwoJd2luZG93X21zGAMgASgNUgh3aW5kb3dNcxIeCgthX2xvbmdfbWVhbhgEIAEoAlIJYUxv'
    'bmdNZWFuEhwKCmFfbG9uZ19taW4YBSABKAJSCGFMb25nTWluEhwKCmFfbG9uZ19tYXgYBiABKA'
    'JSCGFMb25nTWF4EhwKCmFfbGF0X21lYW4YByABKAJSCGFMYXRNZWFuEhoKCWFfbGF0X21pbhgI'
    'IAEoAlIHYUxhdE1pbhIaCglhX2xhdF9tYXgYCSABKAJSB2FMYXRNYXgSFQoGYV9wZWFrGAogAS'
    'gCUgVhUGVhaxIgCgx5YXdfcmF0ZV9kcHMYCyABKAJSCnlhd1JhdGVEcHMSGAoHc2FtcGxlcxgM'
    'IAEoDVIHc2FtcGxlcxInCgNncHMYDSABKAsyFS5mbGVldHB1bHNlLnYxLkdwc0ZpeFIDZ3BzEh'
    'oKCGlnbml0aW9uGA4gASgIUghpZ25pdGlvbhI3Cgp0cmlwX3N0YXRlGA8gASgOMhguZmxlZXRw'
    'dWxzZS52MS5UcmlwU3RhdGVSCXRyaXBTdGF0ZRIZCgh0cmlwX3NlcRgQIAEoDVIHdHJpcFNlcR'
    'IeCgpjYWxpYnJhdGVkGBEgASgIUgpjYWxpYnJhdGVkEhsKCWRlbW9fbW9kZRgSIAEoCFIIZGVt'
    'b01vZGUSHQoKYmF0dGVyeV9tdhgTIAEoDVIJYmF0dGVyeU12EiUKDm91dGJveF9wZW5kaW5nGB'
    'QgASgNUg1vdXRib3hQZW5kaW5nEhcKB2Jvb3RfaWQYFSABKA1SBmJvb3RJZBI0Cgd2ZWhpY2xl'
    'GBYgASgLMhouZmxlZXRwdWxzZS52MS5WZWhpY2xlRGF0YVIHdmVoaWNsZQ==');

@$core.Deprecated('Use eventDescriptor instead')
const Event$json = {
  '1': 'Event',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 13, '10': 'seq'},
    {'1': 'seq_epoch', '3': 2, '4': 1, '5': 13, '10': 'seqEpoch'},
    {'1': 'uptime_ms', '3': 3, '4': 1, '5': 4, '10': 'uptimeMs'},
    {
      '1': 'type',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.EventType',
      '10': 'type'
    },
    {
      '1': 'severity',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.Severity',
      '10': 'severity'
    },
    {'1': 'peak_g', '3': 6, '4': 1, '5': 2, '10': 'peakG'},
    {'1': 'duration_ms', '3': 7, '4': 1, '5': 13, '10': 'durationMs'},
    {
      '1': 'axis',
      '3': 8,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.Axis',
      '10': 'axis'
    },
    {'1': 'injected', '3': 9, '4': 1, '5': 8, '10': 'injected'},
    {'1': 'demo_mode', '3': 10, '4': 1, '5': 8, '10': 'demoMode'},
    {'1': 'trip_seq', '3': 11, '4': 1, '5': 13, '10': 'tripSeq'},
    {
      '1': 'gps',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.fleetpulse.v1.GpsFix',
      '10': 'gps'
    },
    {'1': 'reason', '3': 13, '4': 1, '5': 9, '10': 'reason'},
    {'1': 'boot_id', '3': 14, '4': 1, '5': 13, '10': 'bootId'},
  ],
};

/// Descriptor for `Event`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List eventDescriptor = $convert.base64Decode(
    'CgVFdmVudBIQCgNzZXEYASABKA1SA3NlcRIbCglzZXFfZXBvY2gYAiABKA1SCHNlcUVwb2NoEh'
    'sKCXVwdGltZV9tcxgDIAEoBFIIdXB0aW1lTXMSLAoEdHlwZRgEIAEoDjIYLmZsZWV0cHVsc2Uu'
    'djEuRXZlbnRUeXBlUgR0eXBlEjMKCHNldmVyaXR5GAUgASgOMhcuZmxlZXRwdWxzZS52MS5TZX'
    'Zlcml0eVIIc2V2ZXJpdHkSFQoGcGVha19nGAYgASgCUgVwZWFrRxIfCgtkdXJhdGlvbl9tcxgH'
    'IAEoDVIKZHVyYXRpb25NcxInCgRheGlzGAggASgOMhMuZmxlZXRwdWxzZS52MS5BeGlzUgRheG'
    'lzEhoKCGluamVjdGVkGAkgASgIUghpbmplY3RlZBIbCglkZW1vX21vZGUYCiABKAhSCGRlbW9N'
    'b2RlEhkKCHRyaXBfc2VxGAsgASgNUgd0cmlwU2VxEicKA2dwcxgMIAEoCzIVLmZsZWV0cHVsc2'
    'UudjEuR3BzRml4UgNncHMSFgoGcmVhc29uGA0gASgJUgZyZWFzb24SFwoHYm9vdF9pZBgOIAEo'
    'DVIGYm9vdElk');

@$core.Deprecated('Use deviceInfoDescriptor instead')
const DeviceInfo$json = {
  '1': 'DeviceInfo',
  '2': [
    {'1': 'device_id', '3': 1, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'firmware_version', '3': 2, '4': 1, '5': 9, '10': 'firmwareVersion'},
    {'1': 'build_date', '3': 3, '4': 1, '5': 9, '10': 'buildDate'},
    {'1': 'calibrated', '3': 4, '4': 1, '5': 8, '10': 'calibrated'},
    {'1': 'forward_axis', '3': 5, '4': 1, '5': 9, '10': 'forwardAxis'},
    {'1': 'seq_epoch', '3': 6, '4': 1, '5': 13, '10': 'seqEpoch'},
    {'1': 'demo_mode', '3': 7, '4': 1, '5': 8, '10': 'demoMode'},
    {'1': 'gps_fix', '3': 8, '4': 1, '5': 8, '10': 'gpsFix'},
    {'1': 'boot_id', '3': 9, '4': 1, '5': 13, '10': 'bootId'},
    {'1': 'uptime_ms', '3': 10, '4': 1, '5': 4, '10': 'uptimeMs'},
  ],
};

/// Descriptor for `DeviceInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deviceInfoDescriptor = $convert.base64Decode(
    'CgpEZXZpY2VJbmZvEhsKCWRldmljZV9pZBgBIAEoCVIIZGV2aWNlSWQSKQoQZmlybXdhcmVfdm'
    'Vyc2lvbhgCIAEoCVIPZmlybXdhcmVWZXJzaW9uEh0KCmJ1aWxkX2RhdGUYAyABKAlSCWJ1aWxk'
    'RGF0ZRIeCgpjYWxpYnJhdGVkGAQgASgIUgpjYWxpYnJhdGVkEiEKDGZvcndhcmRfYXhpcxgFIA'
    'EoCVILZm9yd2FyZEF4aXMSGwoJc2VxX2Vwb2NoGAYgASgNUghzZXFFcG9jaBIbCglkZW1vX21v'
    'ZGUYByABKAhSCGRlbW9Nb2RlEhcKB2dwc19maXgYCCABKAhSBmdwc0ZpeBIXCgdib290X2lkGA'
    'kgASgNUgZib290SWQSGwoJdXB0aW1lX21zGAogASgEUgh1cHRpbWVNcw==');

@$core.Deprecated('Use outboxStatusDescriptor instead')
const OutboxStatus$json = {
  '1': 'OutboxStatus',
  '2': [
    {'1': 'events_pending', '3': 1, '4': 1, '5': 13, '10': 'eventsPending'},
    {
      '1': 'summaries_pending',
      '3': 2,
      '4': 1,
      '5': 13,
      '10': 'summariesPending'
    },
    {'1': 'oldest_age_ms', '3': 3, '4': 1, '5': 13, '10': 'oldestAgeMs'},
    {
      '1': 'dropped_summaries',
      '3': 4,
      '4': 1,
      '5': 13,
      '10': 'droppedSummaries'
    },
    {
      '1': 'last_acked_event_seq',
      '3': 5,
      '4': 1,
      '5': 13,
      '10': 'lastAckedEventSeq'
    },
  ],
};

/// Descriptor for `OutboxStatus`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List outboxStatusDescriptor = $convert.base64Decode(
    'CgxPdXRib3hTdGF0dXMSJQoOZXZlbnRzX3BlbmRpbmcYASABKA1SDWV2ZW50c1BlbmRpbmcSKw'
    'oRc3VtbWFyaWVzX3BlbmRpbmcYAiABKA1SEHN1bW1hcmllc1BlbmRpbmcSIgoNb2xkZXN0X2Fn'
    'ZV9tcxgDIAEoDVILb2xkZXN0QWdlTXMSKwoRZHJvcHBlZF9zdW1tYXJpZXMYBCABKA1SEGRyb3'
    'BwZWRTdW1tYXJpZXMSLwoUbGFzdF9hY2tlZF9ldmVudF9zZXEYBSABKA1SEWxhc3RBY2tlZEV2'
    'ZW50U2Vx');

@$core.Deprecated('Use commandDescriptor instead')
const Command$json = {
  '1': 'Command',
  '2': [
    {
      '1': 'type',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.CommandType',
      '10': 'type'
    },
    {'1': 'epoch_ms', '3': 2, '4': 1, '5': 4, '10': 'epochMs'},
    {'1': 'events_up_to', '3': 3, '4': 1, '5': 13, '10': 'eventsUpTo'},
    {'1': 'summaries_up_to', '3': 4, '4': 1, '5': 13, '10': 'summariesUpTo'},
    {'1': 'axis', '3': 5, '4': 1, '5': 9, '10': 'axis'},
    {
      '1': 'event_type',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.EventType',
      '10': 'eventType'
    },
    {'1': 'period_ms', '3': 7, '4': 1, '5': 13, '10': 'periodMs'},
    {'1': 'driver_ref', '3': 8, '4': 1, '5': 9, '10': 'driverRef'},
    {
      '1': 'vehicle_bus',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.VehicleBus',
      '10': 'vehicleBus'
    },
  ],
};

/// Descriptor for `Command`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commandDescriptor = $convert.base64Decode(
    'CgdDb21tYW5kEi4KBHR5cGUYASABKA4yGi5mbGVldHB1bHNlLnYxLkNvbW1hbmRUeXBlUgR0eX'
    'BlEhkKCGVwb2NoX21zGAIgASgEUgdlcG9jaE1zEiAKDGV2ZW50c191cF90bxgDIAEoDVIKZXZl'
    'bnRzVXBUbxImCg9zdW1tYXJpZXNfdXBfdG8YBCABKA1SDXN1bW1hcmllc1VwVG8SEgoEYXhpcx'
    'gFIAEoCVIEYXhpcxI3CgpldmVudF90eXBlGAYgASgOMhguZmxlZXRwdWxzZS52MS5FdmVudFR5'
    'cGVSCWV2ZW50VHlwZRIbCglwZXJpb2RfbXMYByABKA1SCHBlcmlvZE1zEh0KCmRyaXZlcl9yZW'
    'YYCCABKAlSCWRyaXZlclJlZhI6Cgt2ZWhpY2xlX2J1cxgJIAEoDjIZLmZsZWV0cHVsc2UudjEu'
    'VmVoaWNsZUJ1c1IKdmVoaWNsZUJ1cw==');

@$core.Deprecated('Use commandResultDescriptor instead')
const CommandResult$json = {
  '1': 'CommandResult',
  '2': [
    {
      '1': 'type',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.CommandType',
      '10': 'type'
    },
    {'1': 'ok', '3': 2, '4': 1, '5': 8, '10': 'ok'},
    {
      '1': 'error_code',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.fleetpulse.v1.CommandError',
      '10': 'errorCode'
    },
    {'1': 'message', '3': 4, '4': 1, '5': 9, '10': 'message'},
  ],
};

/// Descriptor for `CommandResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commandResultDescriptor = $convert.base64Decode(
    'Cg1Db21tYW5kUmVzdWx0Ei4KBHR5cGUYASABKA4yGi5mbGVldHB1bHNlLnYxLkNvbW1hbmRUeX'
    'BlUgR0eXBlEg4KAm9rGAIgASgIUgJvaxI6CgplcnJvcl9jb2RlGAMgASgOMhsuZmxlZXRwdWxz'
    'ZS52MS5Db21tYW5kRXJyb3JSCWVycm9yQ29kZRIYCgdtZXNzYWdlGAQgASgJUgdtZXNzYWdl');

@$core.Deprecated('Use telemetryBatchDescriptor instead')
const TelemetryBatch$json = {
  '1': 'TelemetryBatch',
  '2': [
    {'1': 'device_id', '3': 1, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'driver_id', '3': 2, '4': 1, '5': 9, '10': 'driverId'},
    {'1': 'clock_offset_ms', '3': 3, '4': 1, '5': 3, '10': 'clockOffsetMs'},
    {'1': 'seq_epoch', '3': 4, '4': 1, '5': 13, '10': 'seqEpoch'},
    {
      '1': 'summaries',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.fleetpulse.v1.Summary',
      '10': 'summaries'
    },
    {
      '1': 'events',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.fleetpulse.v1.Event',
      '10': 'events'
    },
    {'1': 'gateway', '3': 7, '4': 1, '5': 9, '10': 'gateway'},
    {'1': 'boot_id', '3': 8, '4': 1, '5': 13, '10': 'bootId'},
  ],
};

/// Descriptor for `TelemetryBatch`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List telemetryBatchDescriptor = $convert.base64Decode(
    'Cg5UZWxlbWV0cnlCYXRjaBIbCglkZXZpY2VfaWQYASABKAlSCGRldmljZUlkEhsKCWRyaXZlcl'
    '9pZBgCIAEoCVIIZHJpdmVySWQSJgoPY2xvY2tfb2Zmc2V0X21zGAMgASgDUg1jbG9ja09mZnNl'
    'dE1zEhsKCXNlcV9lcG9jaBgEIAEoDVIIc2VxRXBvY2gSNAoJc3VtbWFyaWVzGAUgAygLMhYuZm'
    'xlZXRwdWxzZS52MS5TdW1tYXJ5UglzdW1tYXJpZXMSLAoGZXZlbnRzGAYgAygLMhQuZmxlZXRw'
    'dWxzZS52MS5FdmVudFIGZXZlbnRzEhgKB2dhdGV3YXkYByABKAlSB2dhdGV3YXkSFwoHYm9vdF'
    '9pZBgIIAEoDVIGYm9vdElk');

@$core.Deprecated('Use ingestAckDescriptor instead')
const IngestAck$json = {
  '1': 'IngestAck',
  '2': [
    {'1': 'acked_event_seq', '3': 1, '4': 1, '5': 13, '10': 'ackedEventSeq'},
    {
      '1': 'acked_summary_seq',
      '3': 2,
      '4': 1,
      '5': 13,
      '10': 'ackedSummarySeq'
    },
  ],
};

/// Descriptor for `IngestAck`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List ingestAckDescriptor = $convert.base64Decode(
    'CglJbmdlc3RBY2sSJgoPYWNrZWRfZXZlbnRfc2VxGAEgASgNUg1hY2tlZEV2ZW50U2VxEioKEW'
    'Fja2VkX3N1bW1hcnlfc2VxGAIgASgNUg9hY2tlZFN1bW1hcnlTZXE=');
