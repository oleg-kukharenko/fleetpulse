// This is a generated file - do not edit.
//
// Generated from fleetpulse/v1/fleetpulse.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class EventType extends $pb.ProtobufEnum {
  static const EventType EVENT_TYPE_UNSPECIFIED =
      EventType._(0, _omitEnumNames ? '' : 'EVENT_TYPE_UNSPECIFIED');
  static const EventType HARSH_BRAKING =
      EventType._(1, _omitEnumNames ? '' : 'HARSH_BRAKING');
  static const EventType HARSH_ACCEL =
      EventType._(2, _omitEnumNames ? '' : 'HARSH_ACCEL');
  static const EventType HARSH_CORNERING =
      EventType._(3, _omitEnumNames ? '' : 'HARSH_CORNERING');
  static const EventType OVERREV =
      EventType._(4, _omitEnumNames ? '' : 'OVERREV');
  static const EventType IMPACT =
      EventType._(5, _omitEnumNames ? '' : 'IMPACT');
  static const EventType IGNITION_ON =
      EventType._(10, _omitEnumNames ? '' : 'IGNITION_ON');
  static const EventType IGNITION_OFF =
      EventType._(11, _omitEnumNames ? '' : 'IGNITION_OFF');
  static const EventType TRIP_START =
      EventType._(20, _omitEnumNames ? '' : 'TRIP_START');
  static const EventType TRIP_END =
      EventType._(21, _omitEnumNames ? '' : 'TRIP_END');
  static const EventType CALIBRATED =
      EventType._(30, _omitEnumNames ? '' : 'CALIBRATED');
  static const EventType CALIBRATION_FAILED =
      EventType._(31, _omitEnumNames ? '' : 'CALIBRATION_FAILED');
  static const EventType DEVICE_BOOT =
      EventType._(40, _omitEnumNames ? '' : 'DEVICE_BOOT');

  static const $core.List<EventType> values = <EventType>[
    EVENT_TYPE_UNSPECIFIED,
    HARSH_BRAKING,
    HARSH_ACCEL,
    HARSH_CORNERING,
    OVERREV,
    IMPACT,
    IGNITION_ON,
    IGNITION_OFF,
    TRIP_START,
    TRIP_END,
    CALIBRATED,
    CALIBRATION_FAILED,
    DEVICE_BOOT,
  ];

  static final $core.Map<$core.int, EventType> _byValue =
      $pb.ProtobufEnum.initByValue(values);
  static EventType? valueOf($core.int value) => _byValue[value];

  const EventType._(super.value, super.name);
}

class Severity extends $pb.ProtobufEnum {
  static const Severity SEVERITY_UNSPECIFIED =
      Severity._(0, _omitEnumNames ? '' : 'SEVERITY_UNSPECIFIED');
  static const Severity INFO = Severity._(1, _omitEnumNames ? '' : 'INFO');
  static const Severity WARN = Severity._(2, _omitEnumNames ? '' : 'WARN');
  static const Severity CRITICAL =
      Severity._(3, _omitEnumNames ? '' : 'CRITICAL');

  static const $core.List<Severity> values = <Severity>[
    SEVERITY_UNSPECIFIED,
    INFO,
    WARN,
    CRITICAL,
  ];

  static final $core.List<Severity?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static Severity? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Severity._(super.value, super.name);
}

class Axis extends $pb.ProtobufEnum {
  static const Axis AXIS_UNSPECIFIED =
      Axis._(0, _omitEnumNames ? '' : 'AXIS_UNSPECIFIED');
  static const Axis LONGITUDINAL =
      Axis._(1, _omitEnumNames ? '' : 'LONGITUDINAL');
  static const Axis LATERAL = Axis._(2, _omitEnumNames ? '' : 'LATERAL');
  static const Axis MAGNITUDE = Axis._(3, _omitEnumNames ? '' : 'MAGNITUDE');

  static const $core.List<Axis> values = <Axis>[
    AXIS_UNSPECIFIED,
    LONGITUDINAL,
    LATERAL,
    MAGNITUDE,
  ];

  static final $core.List<Axis?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static Axis? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Axis._(super.value, super.name);
}

class TripState extends $pb.ProtobufEnum {
  static const TripState TRIP_STATE_UNSPECIFIED =
      TripState._(0, _omitEnumNames ? '' : 'TRIP_STATE_UNSPECIFIED');
  static const TripState IDLE = TripState._(1, _omitEnumNames ? '' : 'IDLE');
  static const TripState ARMED = TripState._(2, _omitEnumNames ? '' : 'ARMED');
  static const TripState IN_TRIP =
      TripState._(3, _omitEnumNames ? '' : 'IN_TRIP');
  static const TripState STOPPING =
      TripState._(4, _omitEnumNames ? '' : 'STOPPING');

  static const $core.List<TripState> values = <TripState>[
    TRIP_STATE_UNSPECIFIED,
    IDLE,
    ARMED,
    IN_TRIP,
    STOPPING,
  ];

  static final $core.List<TripState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static TripState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TripState._(super.value, super.name);
}

class CommandType extends $pb.ProtobufEnum {
  static const CommandType CMD_UNSPECIFIED =
      CommandType._(0, _omitEnumNames ? '' : 'CMD_UNSPECIFIED');
  static const CommandType CMD_TIME_SYNC =
      CommandType._(1, _omitEnumNames ? '' : 'CMD_TIME_SYNC');
  static const CommandType CMD_ACK =
      CommandType._(2, _omitEnumNames ? '' : 'CMD_ACK');
  static const CommandType CMD_CALIBRATE_LEVEL =
      CommandType._(3, _omitEnumNames ? '' : 'CMD_CALIBRATE_LEVEL');
  static const CommandType CMD_CALIBRATE_FORWARD =
      CommandType._(4, _omitEnumNames ? '' : 'CMD_CALIBRATE_FORWARD');
  static const CommandType CMD_IGNITION_ON =
      CommandType._(5, _omitEnumNames ? '' : 'CMD_IGNITION_ON');
  static const CommandType CMD_IGNITION_OFF =
      CommandType._(6, _omitEnumNames ? '' : 'CMD_IGNITION_OFF');
  static const CommandType CMD_INJECT_EVENT =
      CommandType._(7, _omitEnumNames ? '' : 'CMD_INJECT_EVENT');
  static const CommandType CMD_SET_SUMMARY_PERIOD =
      CommandType._(8, _omitEnumNames ? '' : 'CMD_SET_SUMMARY_PERIOD');
  static const CommandType CMD_SET_DRIVER =
      CommandType._(9, _omitEnumNames ? '' : 'CMD_SET_DRIVER');
  static const CommandType CMD_SET_THRESHOLDS =
      CommandType._(10, _omitEnumNames ? '' : 'CMD_SET_THRESHOLDS');
  static const CommandType CMD_SET_GPS_RATE =
      CommandType._(11, _omitEnumNames ? '' : 'CMD_SET_GPS_RATE');
  static const CommandType CMD_SET_VEHICLE_BUS =
      CommandType._(12, _omitEnumNames ? '' : 'CMD_SET_VEHICLE_BUS');

  static const $core.List<CommandType> values = <CommandType>[
    CMD_UNSPECIFIED,
    CMD_TIME_SYNC,
    CMD_ACK,
    CMD_CALIBRATE_LEVEL,
    CMD_CALIBRATE_FORWARD,
    CMD_IGNITION_ON,
    CMD_IGNITION_OFF,
    CMD_INJECT_EVENT,
    CMD_SET_SUMMARY_PERIOD,
    CMD_SET_DRIVER,
    CMD_SET_THRESHOLDS,
    CMD_SET_GPS_RATE,
    CMD_SET_VEHICLE_BUS,
  ];

  static final $core.List<CommandType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 12);
  static CommandType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommandType._(super.value, super.name);
}

/// Aggregate of one window (summary_period_ms), notified every window.
/// Vehicle bus protocol the adapter reads (spec §6.14).
class VehicleBus extends $pb.ProtobufEnum {
  static const VehicleBus VEHICLE_BUS_UNSPECIFIED =
      VehicleBus._(0, _omitEnumNames ? '' : 'VEHICLE_BUS_UNSPECIFIED');
  static const VehicleBus J1939 =
      VehicleBus._(1, _omitEnumNames ? '' : 'J1939');
  static const VehicleBus OBD2 = VehicleBus._(2, _omitEnumNames ? '' : 'OBD2');

  static const $core.List<VehicleBus> values = <VehicleBus>[
    VEHICLE_BUS_UNSPECIFIED,
    J1939,
    OBD2,
  ];

  static final $core.List<VehicleBus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static VehicleBus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const VehicleBus._(super.value, super.name);
}

/// Why a command was refused (wire-compatible with the uint32 of spec §6.12).
class CommandError extends $pb.ProtobufEnum {
  static const CommandError COMMAND_ERROR_UNSPECIFIED =
      CommandError._(0, _omitEnumNames ? '' : 'COMMAND_ERROR_UNSPECIFIED');
  static const CommandError MALFORMED =
      CommandError._(1, _omitEnumNames ? '' : 'MALFORMED');
  static const CommandError UNSUPPORTED =
      CommandError._(2, _omitEnumNames ? '' : 'UNSUPPORTED');
  static const CommandError INVALID_ARGUMENT =
      CommandError._(3, _omitEnumNames ? '' : 'INVALID_ARGUMENT');
  static const CommandError NOT_ALLOWED =
      CommandError._(4, _omitEnumNames ? '' : 'NOT_ALLOWED');

  static const $core.List<CommandError> values = <CommandError>[
    COMMAND_ERROR_UNSPECIFIED,
    MALFORMED,
    UNSUPPORTED,
    INVALID_ARGUMENT,
    NOT_ALLOWED,
  ];

  static final $core.List<CommandError?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static CommandError? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommandError._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
