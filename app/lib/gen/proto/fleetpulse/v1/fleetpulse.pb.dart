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

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'fleetpulse.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'fleetpulse.pbenum.dart';

class GpsFix extends $pb.GeneratedMessage {
  factory GpsFix({
    $core.double? lat,
    $core.double? lon,
    $core.double? altM,
    $core.double? speedMps,
    $core.double? headingDeg,
    $core.int? satellites,
    $core.double? hdop,
    $core.bool? simulated,
  }) {
    final result = GpsFix._();
    if (lat != null) result.lat = lat;
    if (lon != null) result.lon = lon;
    if (altM != null) result.altM = altM;
    if (speedMps != null) result.speedMps = speedMps;
    if (headingDeg != null) result.headingDeg = headingDeg;
    if (satellites != null) result.satellites = satellites;
    if (hdop != null) result.hdop = hdop;
    if (simulated != null) result.simulated = simulated;
    return result;
  }

  GpsFix._();

  factory GpsFix.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GpsFix()..mergeFromBuffer(data, registry);
  factory GpsFix.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GpsFix()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GpsFix',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: GpsFix.$_createMessage)
    ..aD(1, _omitFieldNames ? '' : 'lat')
    ..aD(2, _omitFieldNames ? '' : 'lon')
    ..aD(3, _omitFieldNames ? '' : 'altM', fieldType: $pb.PbFieldType.OF)
    ..aD(4, _omitFieldNames ? '' : 'speedMps', fieldType: $pb.PbFieldType.OF)
    ..aD(5, _omitFieldNames ? '' : 'headingDeg', fieldType: $pb.PbFieldType.OF)
    ..aI(6, _omitFieldNames ? '' : 'satellites', fieldType: $pb.PbFieldType.OU3)
    ..aD(7, _omitFieldNames ? '' : 'hdop', fieldType: $pb.PbFieldType.OF)
    ..aOB(8, _omitFieldNames ? '' : 'simulated')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GpsFix clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GpsFix copyWith(void Function(GpsFix) updates) =>
      super.copyWith((message) => updates(message as GpsFix)) as GpsFix;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GpsFix() / GpsFix.new instead')
  static GpsFix create() => GpsFix._();
  static $pb.GeneratedMessage $_createMessage() => GpsFix._();
  @$core.override
  GpsFix createEmptyInstance() => GpsFix._();
  @$core.pragma('dart2js:noInline')
  static GpsFix getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GpsFix>(GpsFix.$_createMessage);
  static GpsFix? _defaultInstance;

  @$pb.TagNumber(1)
  $core.double get lat => $_getN(0);
  @$pb.TagNumber(1)
  set lat($core.double value) => $_setDouble(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLat() => $_has(0);
  @$pb.TagNumber(1)
  void clearLat() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.double get lon => $_getN(1);
  @$pb.TagNumber(2)
  set lon($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLon() => $_has(1);
  @$pb.TagNumber(2)
  void clearLon() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.double get altM => $_getN(2);
  @$pb.TagNumber(3)
  set altM($core.double value) => $_setFloat(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAltM() => $_has(2);
  @$pb.TagNumber(3)
  void clearAltM() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.double get speedMps => $_getN(3);
  @$pb.TagNumber(4)
  set speedMps($core.double value) => $_setFloat(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSpeedMps() => $_has(3);
  @$pb.TagNumber(4)
  void clearSpeedMps() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.double get headingDeg => $_getN(4);
  @$pb.TagNumber(5)
  set headingDeg($core.double value) => $_setFloat(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHeadingDeg() => $_has(4);
  @$pb.TagNumber(5)
  void clearHeadingDeg() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get satellites => $_getIZ(5);
  @$pb.TagNumber(6)
  set satellites($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSatellites() => $_has(5);
  @$pb.TagNumber(6)
  void clearSatellites() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.double get hdop => $_getN(6);
  @$pb.TagNumber(7)
  set hdop($core.double value) => $_setFloat(6, value);
  @$pb.TagNumber(7)
  $core.bool hasHdop() => $_has(6);
  @$pb.TagNumber(7)
  void clearHdop() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get simulated => $_getBF(7);
  @$pb.TagNumber(8)
  set simulated($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSimulated() => $_has(7);
  @$pb.TagNumber(8)
  void clearSimulated() => $_clearField(8);
}

/// Functional data of the vehicle from the bus adapter (ESP32-C3 on CAN):
/// adapter -> module over BLE (adapter GATT service), module -> phone inside
/// Summary.vehicle. A value is present only when the bus reported it; the
/// adapter drops values older than its stale limit.
class VehicleData extends $pb.GeneratedMessage {
  factory VehicleData({
    VehicleBus? bus,
    $core.double? engineRpm,
    $core.double? speedKmh,
    $core.double? coolantC,
    $core.double? fuelRateLph,
    $core.double? engineHours,
    $core.double? fuelUsedL,
    $core.double? odometerKm,
    $core.int? framesPerS,
    $core.int? rxErrors,
    $core.bool? listenOnly,
    $core.String? vin,
    $core.int? activeDtcs,
    $core.int? dm1Lamps,
    $core.double? fuelLevelPct,
  }) {
    final result = VehicleData._();
    if (bus != null) result.bus = bus;
    if (engineRpm != null) result.engineRpm = engineRpm;
    if (speedKmh != null) result.speedKmh = speedKmh;
    if (coolantC != null) result.coolantC = coolantC;
    if (fuelRateLph != null) result.fuelRateLph = fuelRateLph;
    if (engineHours != null) result.engineHours = engineHours;
    if (fuelUsedL != null) result.fuelUsedL = fuelUsedL;
    if (odometerKm != null) result.odometerKm = odometerKm;
    if (framesPerS != null) result.framesPerS = framesPerS;
    if (rxErrors != null) result.rxErrors = rxErrors;
    if (listenOnly != null) result.listenOnly = listenOnly;
    if (vin != null) result.vin = vin;
    if (activeDtcs != null) result.activeDtcs = activeDtcs;
    if (dm1Lamps != null) result.dm1Lamps = dm1Lamps;
    if (fuelLevelPct != null) result.fuelLevelPct = fuelLevelPct;
    return result;
  }

  VehicleData._();

  factory VehicleData.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VehicleData()..mergeFromBuffer(data, registry);
  factory VehicleData.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VehicleData()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VehicleData',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: VehicleData.$_createMessage)
    ..aE<VehicleBus>(1, _omitFieldNames ? '' : 'bus',
        enumValues: VehicleBus.values)
    ..aD(3, _omitFieldNames ? '' : 'engineRpm', fieldType: $pb.PbFieldType.OF)
    ..aD(4, _omitFieldNames ? '' : 'speedKmh', fieldType: $pb.PbFieldType.OF)
    ..aD(5, _omitFieldNames ? '' : 'coolantC', fieldType: $pb.PbFieldType.OF)
    ..aD(6, _omitFieldNames ? '' : 'fuelRateLph', fieldType: $pb.PbFieldType.OF)
    ..aD(7, _omitFieldNames ? '' : 'engineHours', fieldType: $pb.PbFieldType.OF)
    ..aD(8, _omitFieldNames ? '' : 'fuelUsedL', fieldType: $pb.PbFieldType.OF)
    ..aD(9, _omitFieldNames ? '' : 'odometerKm', fieldType: $pb.PbFieldType.OF)
    ..aI(10, _omitFieldNames ? '' : 'framesPerS',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(11, _omitFieldNames ? '' : 'rxErrors', fieldType: $pb.PbFieldType.OU3)
    ..aOB(12, _omitFieldNames ? '' : 'listenOnly')
    ..aOS(13, _omitFieldNames ? '' : 'vin')
    ..aI(14, _omitFieldNames ? '' : 'activeDtcs',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(15, _omitFieldNames ? '' : 'dm1Lamps', fieldType: $pb.PbFieldType.OU3)
    ..aD(16, _omitFieldNames ? '' : 'fuelLevelPct',
        fieldType: $pb.PbFieldType.OF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VehicleData clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VehicleData copyWith(void Function(VehicleData) updates) =>
      super.copyWith((message) => updates(message as VehicleData))
          as VehicleData;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use VehicleData() / VehicleData.new instead')
  static VehicleData create() => VehicleData._();
  static $pb.GeneratedMessage $_createMessage() => VehicleData._();
  @$core.override
  VehicleData createEmptyInstance() => VehicleData._();
  @$core.pragma('dart2js:noInline')
  static VehicleData getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<VehicleData>(
          VehicleData.$_createMessage);
  static VehicleData? _defaultInstance;

  @$pb.TagNumber(1)
  VehicleBus get bus => $_getN(0);
  @$pb.TagNumber(1)
  set bus(VehicleBus value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasBus() => $_has(0);
  @$pb.TagNumber(1)
  void clearBus() => $_clearField(1);

  @$pb.TagNumber(3)
  $core.double get engineRpm => $_getN(1);
  @$pb.TagNumber(3)
  set engineRpm($core.double value) => $_setFloat(1, value);
  @$pb.TagNumber(3)
  $core.bool hasEngineRpm() => $_has(1);
  @$pb.TagNumber(3)
  void clearEngineRpm() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.double get speedKmh => $_getN(2);
  @$pb.TagNumber(4)
  set speedKmh($core.double value) => $_setFloat(2, value);
  @$pb.TagNumber(4)
  $core.bool hasSpeedKmh() => $_has(2);
  @$pb.TagNumber(4)
  void clearSpeedKmh() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.double get coolantC => $_getN(3);
  @$pb.TagNumber(5)
  set coolantC($core.double value) => $_setFloat(3, value);
  @$pb.TagNumber(5)
  $core.bool hasCoolantC() => $_has(3);
  @$pb.TagNumber(5)
  void clearCoolantC() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.double get fuelRateLph => $_getN(4);
  @$pb.TagNumber(6)
  set fuelRateLph($core.double value) => $_setFloat(4, value);
  @$pb.TagNumber(6)
  $core.bool hasFuelRateLph() => $_has(4);
  @$pb.TagNumber(6)
  void clearFuelRateLph() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.double get engineHours => $_getN(5);
  @$pb.TagNumber(7)
  set engineHours($core.double value) => $_setFloat(5, value);
  @$pb.TagNumber(7)
  $core.bool hasEngineHours() => $_has(5);
  @$pb.TagNumber(7)
  void clearEngineHours() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.double get fuelUsedL => $_getN(6);
  @$pb.TagNumber(8)
  set fuelUsedL($core.double value) => $_setFloat(6, value);
  @$pb.TagNumber(8)
  $core.bool hasFuelUsedL() => $_has(6);
  @$pb.TagNumber(8)
  void clearFuelUsedL() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.double get odometerKm => $_getN(7);
  @$pb.TagNumber(9)
  set odometerKm($core.double value) => $_setFloat(7, value);
  @$pb.TagNumber(9)
  $core.bool hasOdometerKm() => $_has(7);
  @$pb.TagNumber(9)
  void clearOdometerKm() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.int get framesPerS => $_getIZ(8);
  @$pb.TagNumber(10)
  set framesPerS($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(10)
  $core.bool hasFramesPerS() => $_has(8);
  @$pb.TagNumber(10)
  void clearFramesPerS() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.int get rxErrors => $_getIZ(9);
  @$pb.TagNumber(11)
  set rxErrors($core.int value) => $_setUnsignedInt32(9, value);
  @$pb.TagNumber(11)
  $core.bool hasRxErrors() => $_has(9);
  @$pb.TagNumber(11)
  void clearRxErrors() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.bool get listenOnly => $_getBF(10);
  @$pb.TagNumber(12)
  set listenOnly($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(12)
  $core.bool hasListenOnly() => $_has(10);
  @$pb.TagNumber(12)
  void clearListenOnly() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.String get vin => $_getSZ(11);
  @$pb.TagNumber(13)
  set vin($core.String value) => $_setString(11, value);
  @$pb.TagNumber(13)
  $core.bool hasVin() => $_has(11);
  @$pb.TagNumber(13)
  void clearVin() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.int get activeDtcs => $_getIZ(12);
  @$pb.TagNumber(14)
  set activeDtcs($core.int value) => $_setUnsignedInt32(12, value);
  @$pb.TagNumber(14)
  $core.bool hasActiveDtcs() => $_has(12);
  @$pb.TagNumber(14)
  void clearActiveDtcs() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.int get dm1Lamps => $_getIZ(13);
  @$pb.TagNumber(15)
  set dm1Lamps($core.int value) => $_setUnsignedInt32(13, value);
  @$pb.TagNumber(15)
  $core.bool hasDm1Lamps() => $_has(13);
  @$pb.TagNumber(15)
  void clearDm1Lamps() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.double get fuelLevelPct => $_getN(14);
  @$pb.TagNumber(16)
  set fuelLevelPct($core.double value) => $_setFloat(14, value);
  @$pb.TagNumber(16)
  $core.bool hasFuelLevelPct() => $_has(14);
  @$pb.TagNumber(16)
  void clearFuelLevelPct() => $_clearField(16);
}

/// Module -> bus adapter: write to the adapter control characteristic
/// (protocol.yaml ble.adapter.uuids.control). The adapter stores the protocol
/// and restarts its CAN controller with that protocol's bit rate.
class AdapterControl extends $pb.GeneratedMessage {
  factory AdapterControl({
    VehicleBus? bus,
  }) {
    final result = AdapterControl._();
    if (bus != null) result.bus = bus;
    return result;
  }

  AdapterControl._();

  factory AdapterControl.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AdapterControl()..mergeFromBuffer(data, registry);
  factory AdapterControl.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AdapterControl()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AdapterControl',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: AdapterControl.$_createMessage)
    ..aE<VehicleBus>(1, _omitFieldNames ? '' : 'bus',
        enumValues: VehicleBus.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdapterControl clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdapterControl copyWith(void Function(AdapterControl) updates) =>
      super.copyWith((message) => updates(message as AdapterControl))
          as AdapterControl;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AdapterControl() / AdapterControl.new instead')
  static AdapterControl create() => AdapterControl._();
  static $pb.GeneratedMessage $_createMessage() => AdapterControl._();
  @$core.override
  AdapterControl createEmptyInstance() => AdapterControl._();
  @$core.pragma('dart2js:noInline')
  static AdapterControl getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AdapterControl>(
          AdapterControl.$_createMessage);
  static AdapterControl? _defaultInstance;

  @$pb.TagNumber(1)
  VehicleBus get bus => $_getN(0);
  @$pb.TagNumber(1)
  set bus(VehicleBus value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasBus() => $_has(0);
  @$pb.TagNumber(1)
  void clearBus() => $_clearField(1);
}

class Summary extends $pb.GeneratedMessage {
  factory Summary({
    $core.int? seq,
    $fixnum.Int64? uptimeMs,
    $core.int? windowMs,
    $core.double? aLongMean,
    $core.double? aLongMin,
    $core.double? aLongMax,
    $core.double? aLatMean,
    $core.double? aLatMin,
    $core.double? aLatMax,
    $core.double? aPeak,
    $core.double? yawRateDps,
    $core.int? samples,
    GpsFix? gps,
    $core.bool? ignition,
    TripState? tripState,
    $core.int? tripSeq,
    $core.bool? calibrated,
    $core.bool? demoMode,
    $core.int? batteryMv,
    $core.int? outboxPending,
    $core.int? bootId,
    VehicleData? vehicle,
  }) {
    final result = Summary._();
    if (seq != null) result.seq = seq;
    if (uptimeMs != null) result.uptimeMs = uptimeMs;
    if (windowMs != null) result.windowMs = windowMs;
    if (aLongMean != null) result.aLongMean = aLongMean;
    if (aLongMin != null) result.aLongMin = aLongMin;
    if (aLongMax != null) result.aLongMax = aLongMax;
    if (aLatMean != null) result.aLatMean = aLatMean;
    if (aLatMin != null) result.aLatMin = aLatMin;
    if (aLatMax != null) result.aLatMax = aLatMax;
    if (aPeak != null) result.aPeak = aPeak;
    if (yawRateDps != null) result.yawRateDps = yawRateDps;
    if (samples != null) result.samples = samples;
    if (gps != null) result.gps = gps;
    if (ignition != null) result.ignition = ignition;
    if (tripState != null) result.tripState = tripState;
    if (tripSeq != null) result.tripSeq = tripSeq;
    if (calibrated != null) result.calibrated = calibrated;
    if (demoMode != null) result.demoMode = demoMode;
    if (batteryMv != null) result.batteryMv = batteryMv;
    if (outboxPending != null) result.outboxPending = outboxPending;
    if (bootId != null) result.bootId = bootId;
    if (vehicle != null) result.vehicle = vehicle;
    return result;
  }

  Summary._();

  factory Summary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Summary()..mergeFromBuffer(data, registry);
  factory Summary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Summary()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Summary',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: Summary.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'seq', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'uptimeMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'windowMs', fieldType: $pb.PbFieldType.OU3)
    ..aD(4, _omitFieldNames ? '' : 'aLongMean', fieldType: $pb.PbFieldType.OF)
    ..aD(5, _omitFieldNames ? '' : 'aLongMin', fieldType: $pb.PbFieldType.OF)
    ..aD(6, _omitFieldNames ? '' : 'aLongMax', fieldType: $pb.PbFieldType.OF)
    ..aD(7, _omitFieldNames ? '' : 'aLatMean', fieldType: $pb.PbFieldType.OF)
    ..aD(8, _omitFieldNames ? '' : 'aLatMin', fieldType: $pb.PbFieldType.OF)
    ..aD(9, _omitFieldNames ? '' : 'aLatMax', fieldType: $pb.PbFieldType.OF)
    ..aD(10, _omitFieldNames ? '' : 'aPeak', fieldType: $pb.PbFieldType.OF)
    ..aD(11, _omitFieldNames ? '' : 'yawRateDps', fieldType: $pb.PbFieldType.OF)
    ..aI(12, _omitFieldNames ? '' : 'samples', fieldType: $pb.PbFieldType.OU3)
    ..aOM<GpsFix>(13, _omitFieldNames ? '' : 'gps',
        subBuilder: GpsFix.$_createMessage)
    ..aOB(14, _omitFieldNames ? '' : 'ignition')
    ..aE<TripState>(15, _omitFieldNames ? '' : 'tripState',
        enumValues: TripState.values)
    ..aI(16, _omitFieldNames ? '' : 'tripSeq', fieldType: $pb.PbFieldType.OU3)
    ..aOB(17, _omitFieldNames ? '' : 'calibrated')
    ..aOB(18, _omitFieldNames ? '' : 'demoMode')
    ..aI(19, _omitFieldNames ? '' : 'batteryMv', fieldType: $pb.PbFieldType.OU3)
    ..aI(20, _omitFieldNames ? '' : 'outboxPending',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(21, _omitFieldNames ? '' : 'bootId', fieldType: $pb.PbFieldType.OU3)
    ..aOM<VehicleData>(22, _omitFieldNames ? '' : 'vehicle',
        subBuilder: VehicleData.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Summary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Summary copyWith(void Function(Summary) updates) =>
      super.copyWith((message) => updates(message as Summary)) as Summary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Summary() / Summary.new instead')
  static Summary create() => Summary._();
  static $pb.GeneratedMessage $_createMessage() => Summary._();
  @$core.override
  Summary createEmptyInstance() => Summary._();
  @$core.pragma('dart2js:noInline')
  static Summary getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Summary>(Summary.$_createMessage);
  static Summary? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get seq => $_getIZ(0);
  @$pb.TagNumber(1)
  set seq($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearSeq() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get uptimeMs => $_getI64(1);
  @$pb.TagNumber(2)
  set uptimeMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUptimeMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearUptimeMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get windowMs => $_getIZ(2);
  @$pb.TagNumber(3)
  set windowMs($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasWindowMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearWindowMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.double get aLongMean => $_getN(3);
  @$pb.TagNumber(4)
  set aLongMean($core.double value) => $_setFloat(3, value);
  @$pb.TagNumber(4)
  $core.bool hasALongMean() => $_has(3);
  @$pb.TagNumber(4)
  void clearALongMean() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.double get aLongMin => $_getN(4);
  @$pb.TagNumber(5)
  set aLongMin($core.double value) => $_setFloat(4, value);
  @$pb.TagNumber(5)
  $core.bool hasALongMin() => $_has(4);
  @$pb.TagNumber(5)
  void clearALongMin() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.double get aLongMax => $_getN(5);
  @$pb.TagNumber(6)
  set aLongMax($core.double value) => $_setFloat(5, value);
  @$pb.TagNumber(6)
  $core.bool hasALongMax() => $_has(5);
  @$pb.TagNumber(6)
  void clearALongMax() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.double get aLatMean => $_getN(6);
  @$pb.TagNumber(7)
  set aLatMean($core.double value) => $_setFloat(6, value);
  @$pb.TagNumber(7)
  $core.bool hasALatMean() => $_has(6);
  @$pb.TagNumber(7)
  void clearALatMean() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.double get aLatMin => $_getN(7);
  @$pb.TagNumber(8)
  set aLatMin($core.double value) => $_setFloat(7, value);
  @$pb.TagNumber(8)
  $core.bool hasALatMin() => $_has(7);
  @$pb.TagNumber(8)
  void clearALatMin() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.double get aLatMax => $_getN(8);
  @$pb.TagNumber(9)
  set aLatMax($core.double value) => $_setFloat(8, value);
  @$pb.TagNumber(9)
  $core.bool hasALatMax() => $_has(8);
  @$pb.TagNumber(9)
  void clearALatMax() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.double get aPeak => $_getN(9);
  @$pb.TagNumber(10)
  set aPeak($core.double value) => $_setFloat(9, value);
  @$pb.TagNumber(10)
  $core.bool hasAPeak() => $_has(9);
  @$pb.TagNumber(10)
  void clearAPeak() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.double get yawRateDps => $_getN(10);
  @$pb.TagNumber(11)
  set yawRateDps($core.double value) => $_setFloat(10, value);
  @$pb.TagNumber(11)
  $core.bool hasYawRateDps() => $_has(10);
  @$pb.TagNumber(11)
  void clearYawRateDps() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.int get samples => $_getIZ(11);
  @$pb.TagNumber(12)
  set samples($core.int value) => $_setUnsignedInt32(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSamples() => $_has(11);
  @$pb.TagNumber(12)
  void clearSamples() => $_clearField(12);

  @$pb.TagNumber(13)
  GpsFix get gps => $_getN(12);
  @$pb.TagNumber(13)
  set gps(GpsFix value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasGps() => $_has(12);
  @$pb.TagNumber(13)
  void clearGps() => $_clearField(13);
  @$pb.TagNumber(13)
  GpsFix ensureGps() => $_ensure(12);

  @$pb.TagNumber(14)
  $core.bool get ignition => $_getBF(13);
  @$pb.TagNumber(14)
  set ignition($core.bool value) => $_setBool(13, value);
  @$pb.TagNumber(14)
  $core.bool hasIgnition() => $_has(13);
  @$pb.TagNumber(14)
  void clearIgnition() => $_clearField(14);

  @$pb.TagNumber(15)
  TripState get tripState => $_getN(14);
  @$pb.TagNumber(15)
  set tripState(TripState value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasTripState() => $_has(14);
  @$pb.TagNumber(15)
  void clearTripState() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.int get tripSeq => $_getIZ(15);
  @$pb.TagNumber(16)
  set tripSeq($core.int value) => $_setUnsignedInt32(15, value);
  @$pb.TagNumber(16)
  $core.bool hasTripSeq() => $_has(15);
  @$pb.TagNumber(16)
  void clearTripSeq() => $_clearField(16);

  @$pb.TagNumber(17)
  $core.bool get calibrated => $_getBF(16);
  @$pb.TagNumber(17)
  set calibrated($core.bool value) => $_setBool(16, value);
  @$pb.TagNumber(17)
  $core.bool hasCalibrated() => $_has(16);
  @$pb.TagNumber(17)
  void clearCalibrated() => $_clearField(17);

  @$pb.TagNumber(18)
  $core.bool get demoMode => $_getBF(17);
  @$pb.TagNumber(18)
  set demoMode($core.bool value) => $_setBool(17, value);
  @$pb.TagNumber(18)
  $core.bool hasDemoMode() => $_has(17);
  @$pb.TagNumber(18)
  void clearDemoMode() => $_clearField(18);

  @$pb.TagNumber(19)
  $core.int get batteryMv => $_getIZ(18);
  @$pb.TagNumber(19)
  set batteryMv($core.int value) => $_setUnsignedInt32(18, value);
  @$pb.TagNumber(19)
  $core.bool hasBatteryMv() => $_has(18);
  @$pb.TagNumber(19)
  void clearBatteryMv() => $_clearField(19);

  @$pb.TagNumber(20)
  $core.int get outboxPending => $_getIZ(19);
  @$pb.TagNumber(20)
  set outboxPending($core.int value) => $_setUnsignedInt32(19, value);
  @$pb.TagNumber(20)
  $core.bool hasOutboxPending() => $_has(19);
  @$pb.TagNumber(20)
  void clearOutboxPending() => $_clearField(20);

  @$pb.TagNumber(21)
  $core.int get bootId => $_getIZ(20);
  @$pb.TagNumber(21)
  set bootId($core.int value) => $_setUnsignedInt32(20, value);
  @$pb.TagNumber(21)
  $core.bool hasBootId() => $_has(20);
  @$pb.TagNumber(21)
  void clearBootId() => $_clearField(21);

  @$pb.TagNumber(22)
  VehicleData get vehicle => $_getN(21);
  @$pb.TagNumber(22)
  set vehicle(VehicleData value) => $_setField(22, value);
  @$pb.TagNumber(22)
  $core.bool hasVehicle() => $_has(21);
  @$pb.TagNumber(22)
  void clearVehicle() => $_clearField(22);
  @$pb.TagNumber(22)
  VehicleData ensureVehicle() => $_ensure(21);
}

class Event extends $pb.GeneratedMessage {
  factory Event({
    $core.int? seq,
    $core.int? seqEpoch,
    $fixnum.Int64? uptimeMs,
    EventType? type,
    Severity? severity,
    $core.double? peakG,
    $core.int? durationMs,
    Axis? axis,
    $core.bool? injected,
    $core.bool? demoMode,
    $core.int? tripSeq,
    GpsFix? gps,
    $core.String? reason,
    $core.int? bootId,
  }) {
    final result = Event._();
    if (seq != null) result.seq = seq;
    if (seqEpoch != null) result.seqEpoch = seqEpoch;
    if (uptimeMs != null) result.uptimeMs = uptimeMs;
    if (type != null) result.type = type;
    if (severity != null) result.severity = severity;
    if (peakG != null) result.peakG = peakG;
    if (durationMs != null) result.durationMs = durationMs;
    if (axis != null) result.axis = axis;
    if (injected != null) result.injected = injected;
    if (demoMode != null) result.demoMode = demoMode;
    if (tripSeq != null) result.tripSeq = tripSeq;
    if (gps != null) result.gps = gps;
    if (reason != null) result.reason = reason;
    if (bootId != null) result.bootId = bootId;
    return result;
  }

  Event._();

  factory Event.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Event()..mergeFromBuffer(data, registry);
  factory Event.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Event()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Event',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: Event.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'seq', fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'seqEpoch', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'uptimeMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aE<EventType>(4, _omitFieldNames ? '' : 'type',
        enumValues: EventType.values)
    ..aE<Severity>(5, _omitFieldNames ? '' : 'severity',
        enumValues: Severity.values)
    ..aD(6, _omitFieldNames ? '' : 'peakG', fieldType: $pb.PbFieldType.OF)
    ..aI(7, _omitFieldNames ? '' : 'durationMs', fieldType: $pb.PbFieldType.OU3)
    ..aE<Axis>(8, _omitFieldNames ? '' : 'axis', enumValues: Axis.values)
    ..aOB(9, _omitFieldNames ? '' : 'injected')
    ..aOB(10, _omitFieldNames ? '' : 'demoMode')
    ..aI(11, _omitFieldNames ? '' : 'tripSeq', fieldType: $pb.PbFieldType.OU3)
    ..aOM<GpsFix>(12, _omitFieldNames ? '' : 'gps',
        subBuilder: GpsFix.$_createMessage)
    ..aOS(13, _omitFieldNames ? '' : 'reason')
    ..aI(14, _omitFieldNames ? '' : 'bootId', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Event clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Event copyWith(void Function(Event) updates) =>
      super.copyWith((message) => updates(message as Event)) as Event;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Event() / Event.new instead')
  static Event create() => Event._();
  static $pb.GeneratedMessage $_createMessage() => Event._();
  @$core.override
  Event createEmptyInstance() => Event._();
  @$core.pragma('dart2js:noInline')
  static Event getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Event>(Event.$_createMessage);
  static Event? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get seq => $_getIZ(0);
  @$pb.TagNumber(1)
  set seq($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearSeq() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get seqEpoch => $_getIZ(1);
  @$pb.TagNumber(2)
  set seqEpoch($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeqEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeqEpoch() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get uptimeMs => $_getI64(2);
  @$pb.TagNumber(3)
  set uptimeMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUptimeMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearUptimeMs() => $_clearField(3);

  @$pb.TagNumber(4)
  EventType get type => $_getN(3);
  @$pb.TagNumber(4)
  set type(EventType value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasType() => $_has(3);
  @$pb.TagNumber(4)
  void clearType() => $_clearField(4);

  @$pb.TagNumber(5)
  Severity get severity => $_getN(4);
  @$pb.TagNumber(5)
  set severity(Severity value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasSeverity() => $_has(4);
  @$pb.TagNumber(5)
  void clearSeverity() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.double get peakG => $_getN(5);
  @$pb.TagNumber(6)
  set peakG($core.double value) => $_setFloat(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPeakG() => $_has(5);
  @$pb.TagNumber(6)
  void clearPeakG() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get durationMs => $_getIZ(6);
  @$pb.TagNumber(7)
  set durationMs($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDurationMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearDurationMs() => $_clearField(7);

  @$pb.TagNumber(8)
  Axis get axis => $_getN(7);
  @$pb.TagNumber(8)
  set axis(Axis value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasAxis() => $_has(7);
  @$pb.TagNumber(8)
  void clearAxis() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.bool get injected => $_getBF(8);
  @$pb.TagNumber(9)
  set injected($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasInjected() => $_has(8);
  @$pb.TagNumber(9)
  void clearInjected() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.bool get demoMode => $_getBF(9);
  @$pb.TagNumber(10)
  set demoMode($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasDemoMode() => $_has(9);
  @$pb.TagNumber(10)
  void clearDemoMode() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.int get tripSeq => $_getIZ(10);
  @$pb.TagNumber(11)
  set tripSeq($core.int value) => $_setUnsignedInt32(10, value);
  @$pb.TagNumber(11)
  $core.bool hasTripSeq() => $_has(10);
  @$pb.TagNumber(11)
  void clearTripSeq() => $_clearField(11);

  @$pb.TagNumber(12)
  GpsFix get gps => $_getN(11);
  @$pb.TagNumber(12)
  set gps(GpsFix value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasGps() => $_has(11);
  @$pb.TagNumber(12)
  void clearGps() => $_clearField(12);
  @$pb.TagNumber(12)
  GpsFix ensureGps() => $_ensure(11);

  @$pb.TagNumber(13)
  $core.String get reason => $_getSZ(12);
  @$pb.TagNumber(13)
  set reason($core.String value) => $_setString(12, value);
  @$pb.TagNumber(13)
  $core.bool hasReason() => $_has(12);
  @$pb.TagNumber(13)
  void clearReason() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.int get bootId => $_getIZ(13);
  @$pb.TagNumber(14)
  set bootId($core.int value) => $_setUnsignedInt32(13, value);
  @$pb.TagNumber(14)
  $core.bool hasBootId() => $_has(13);
  @$pb.TagNumber(14)
  void clearBootId() => $_clearField(14);
}

class DeviceInfo extends $pb.GeneratedMessage {
  factory DeviceInfo({
    $core.String? deviceId,
    $core.String? firmwareVersion,
    $core.String? buildDate,
    $core.bool? calibrated,
    $core.String? forwardAxis,
    $core.int? seqEpoch,
    $core.bool? demoMode,
    $core.bool? gpsFix,
    $core.int? bootId,
    $fixnum.Int64? uptimeMs,
  }) {
    final result = DeviceInfo._();
    if (deviceId != null) result.deviceId = deviceId;
    if (firmwareVersion != null) result.firmwareVersion = firmwareVersion;
    if (buildDate != null) result.buildDate = buildDate;
    if (calibrated != null) result.calibrated = calibrated;
    if (forwardAxis != null) result.forwardAxis = forwardAxis;
    if (seqEpoch != null) result.seqEpoch = seqEpoch;
    if (demoMode != null) result.demoMode = demoMode;
    if (gpsFix != null) result.gpsFix = gpsFix;
    if (bootId != null) result.bootId = bootId;
    if (uptimeMs != null) result.uptimeMs = uptimeMs;
    return result;
  }

  DeviceInfo._();

  factory DeviceInfo.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceInfo()..mergeFromBuffer(data, registry);
  factory DeviceInfo.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceInfo()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeviceInfo',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: DeviceInfo.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'deviceId')
    ..aOS(2, _omitFieldNames ? '' : 'firmwareVersion')
    ..aOS(3, _omitFieldNames ? '' : 'buildDate')
    ..aOB(4, _omitFieldNames ? '' : 'calibrated')
    ..aOS(5, _omitFieldNames ? '' : 'forwardAxis')
    ..aI(6, _omitFieldNames ? '' : 'seqEpoch', fieldType: $pb.PbFieldType.OU3)
    ..aOB(7, _omitFieldNames ? '' : 'demoMode')
    ..aOB(8, _omitFieldNames ? '' : 'gpsFix')
    ..aI(9, _omitFieldNames ? '' : 'bootId', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        10, _omitFieldNames ? '' : 'uptimeMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceInfo clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceInfo copyWith(void Function(DeviceInfo) updates) =>
      super.copyWith((message) => updates(message as DeviceInfo)) as DeviceInfo;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeviceInfo() / DeviceInfo.new instead')
  static DeviceInfo create() => DeviceInfo._();
  static $pb.GeneratedMessage $_createMessage() => DeviceInfo._();
  @$core.override
  DeviceInfo createEmptyInstance() => DeviceInfo._();
  @$core.pragma('dart2js:noInline')
  static DeviceInfo getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeviceInfo>(DeviceInfo.$_createMessage);
  static DeviceInfo? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get deviceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set deviceId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeviceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeviceId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get firmwareVersion => $_getSZ(1);
  @$pb.TagNumber(2)
  set firmwareVersion($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFirmwareVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearFirmwareVersion() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get buildDate => $_getSZ(2);
  @$pb.TagNumber(3)
  set buildDate($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBuildDate() => $_has(2);
  @$pb.TagNumber(3)
  void clearBuildDate() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get calibrated => $_getBF(3);
  @$pb.TagNumber(4)
  set calibrated($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCalibrated() => $_has(3);
  @$pb.TagNumber(4)
  void clearCalibrated() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get forwardAxis => $_getSZ(4);
  @$pb.TagNumber(5)
  set forwardAxis($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasForwardAxis() => $_has(4);
  @$pb.TagNumber(5)
  void clearForwardAxis() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get seqEpoch => $_getIZ(5);
  @$pb.TagNumber(6)
  set seqEpoch($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSeqEpoch() => $_has(5);
  @$pb.TagNumber(6)
  void clearSeqEpoch() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get demoMode => $_getBF(6);
  @$pb.TagNumber(7)
  set demoMode($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDemoMode() => $_has(6);
  @$pb.TagNumber(7)
  void clearDemoMode() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get gpsFix => $_getBF(7);
  @$pb.TagNumber(8)
  set gpsFix($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasGpsFix() => $_has(7);
  @$pb.TagNumber(8)
  void clearGpsFix() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.int get bootId => $_getIZ(8);
  @$pb.TagNumber(9)
  set bootId($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasBootId() => $_has(8);
  @$pb.TagNumber(9)
  void clearBootId() => $_clearField(9);

  /// Uptime at the read: the gateway's clock_offset_ms = epoch at the read
  /// (midpoint of the request) - uptime_ms (ADR 0003).
  @$pb.TagNumber(10)
  $fixnum.Int64 get uptimeMs => $_getI64(9);
  @$pb.TagNumber(10)
  set uptimeMs($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasUptimeMs() => $_has(9);
  @$pb.TagNumber(10)
  void clearUptimeMs() => $_clearField(10);
}

class OutboxStatus extends $pb.GeneratedMessage {
  factory OutboxStatus({
    $core.int? eventsPending,
    $core.int? summariesPending,
    $core.int? oldestAgeMs,
    $core.int? droppedSummaries,
    $core.int? lastAckedEventSeq,
  }) {
    final result = OutboxStatus._();
    if (eventsPending != null) result.eventsPending = eventsPending;
    if (summariesPending != null) result.summariesPending = summariesPending;
    if (oldestAgeMs != null) result.oldestAgeMs = oldestAgeMs;
    if (droppedSummaries != null) result.droppedSummaries = droppedSummaries;
    if (lastAckedEventSeq != null) result.lastAckedEventSeq = lastAckedEventSeq;
    return result;
  }

  OutboxStatus._();

  factory OutboxStatus.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OutboxStatus()..mergeFromBuffer(data, registry);
  factory OutboxStatus.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OutboxStatus()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OutboxStatus',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: OutboxStatus.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'eventsPending',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'summariesPending',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'oldestAgeMs',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(4, _omitFieldNames ? '' : 'droppedSummaries',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(5, _omitFieldNames ? '' : 'lastAckedEventSeq',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OutboxStatus clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OutboxStatus copyWith(void Function(OutboxStatus) updates) =>
      super.copyWith((message) => updates(message as OutboxStatus))
          as OutboxStatus;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use OutboxStatus() / OutboxStatus.new instead')
  static OutboxStatus create() => OutboxStatus._();
  static $pb.GeneratedMessage $_createMessage() => OutboxStatus._();
  @$core.override
  OutboxStatus createEmptyInstance() => OutboxStatus._();
  @$core.pragma('dart2js:noInline')
  static OutboxStatus getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<OutboxStatus>(
          OutboxStatus.$_createMessage);
  static OutboxStatus? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get eventsPending => $_getIZ(0);
  @$pb.TagNumber(1)
  set eventsPending($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEventsPending() => $_has(0);
  @$pb.TagNumber(1)
  void clearEventsPending() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get summariesPending => $_getIZ(1);
  @$pb.TagNumber(2)
  set summariesPending($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSummariesPending() => $_has(1);
  @$pb.TagNumber(2)
  void clearSummariesPending() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get oldestAgeMs => $_getIZ(2);
  @$pb.TagNumber(3)
  set oldestAgeMs($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasOldestAgeMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearOldestAgeMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get droppedSummaries => $_getIZ(3);
  @$pb.TagNumber(4)
  set droppedSummaries($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDroppedSummaries() => $_has(3);
  @$pb.TagNumber(4)
  void clearDroppedSummaries() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get lastAckedEventSeq => $_getIZ(4);
  @$pb.TagNumber(5)
  set lastAckedEventSeq($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLastAckedEventSeq() => $_has(4);
  @$pb.TagNumber(5)
  void clearLastAckedEventSeq() => $_clearField(5);
}

class Command extends $pb.GeneratedMessage {
  factory Command({
    CommandType? type,
    $fixnum.Int64? epochMs,
    $core.int? eventsUpTo,
    $core.int? summariesUpTo,
    $core.String? axis,
    EventType? eventType,
    $core.int? periodMs,
    $core.String? driverRef,
    VehicleBus? vehicleBus,
  }) {
    final result = Command._();
    if (type != null) result.type = type;
    if (epochMs != null) result.epochMs = epochMs;
    if (eventsUpTo != null) result.eventsUpTo = eventsUpTo;
    if (summariesUpTo != null) result.summariesUpTo = summariesUpTo;
    if (axis != null) result.axis = axis;
    if (eventType != null) result.eventType = eventType;
    if (periodMs != null) result.periodMs = periodMs;
    if (driverRef != null) result.driverRef = driverRef;
    if (vehicleBus != null) result.vehicleBus = vehicleBus;
    return result;
  }

  Command._();

  factory Command.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Command()..mergeFromBuffer(data, registry);
  factory Command.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Command()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Command',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: Command.$_createMessage)
    ..aE<CommandType>(1, _omitFieldNames ? '' : 'type',
        enumValues: CommandType.values)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'epochMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'eventsUpTo', fieldType: $pb.PbFieldType.OU3)
    ..aI(4, _omitFieldNames ? '' : 'summariesUpTo',
        fieldType: $pb.PbFieldType.OU3)
    ..aOS(5, _omitFieldNames ? '' : 'axis')
    ..aE<EventType>(6, _omitFieldNames ? '' : 'eventType',
        enumValues: EventType.values)
    ..aI(7, _omitFieldNames ? '' : 'periodMs', fieldType: $pb.PbFieldType.OU3)
    ..aOS(8, _omitFieldNames ? '' : 'driverRef')
    ..aE<VehicleBus>(9, _omitFieldNames ? '' : 'vehicleBus',
        enumValues: VehicleBus.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Command clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Command copyWith(void Function(Command) updates) =>
      super.copyWith((message) => updates(message as Command)) as Command;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Command() / Command.new instead')
  static Command create() => Command._();
  static $pb.GeneratedMessage $_createMessage() => Command._();
  @$core.override
  Command createEmptyInstance() => Command._();
  @$core.pragma('dart2js:noInline')
  static Command getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Command>(Command.$_createMessage);
  static Command? _defaultInstance;

  @$pb.TagNumber(1)
  CommandType get type => $_getN(0);
  @$pb.TagNumber(1)
  set type(CommandType value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasType() => $_has(0);
  @$pb.TagNumber(1)
  void clearType() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get epochMs => $_getI64(1);
  @$pb.TagNumber(2)
  set epochMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEpochMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearEpochMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get eventsUpTo => $_getIZ(2);
  @$pb.TagNumber(3)
  set eventsUpTo($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEventsUpTo() => $_has(2);
  @$pb.TagNumber(3)
  void clearEventsUpTo() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get summariesUpTo => $_getIZ(3);
  @$pb.TagNumber(4)
  set summariesUpTo($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSummariesUpTo() => $_has(3);
  @$pb.TagNumber(4)
  void clearSummariesUpTo() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get axis => $_getSZ(4);
  @$pb.TagNumber(5)
  set axis($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAxis() => $_has(4);
  @$pb.TagNumber(5)
  void clearAxis() => $_clearField(5);

  @$pb.TagNumber(6)
  EventType get eventType => $_getN(5);
  @$pb.TagNumber(6)
  set eventType(EventType value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasEventType() => $_has(5);
  @$pb.TagNumber(6)
  void clearEventType() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get periodMs => $_getIZ(6);
  @$pb.TagNumber(7)
  set periodMs($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasPeriodMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearPeriodMs() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get driverRef => $_getSZ(7);
  @$pb.TagNumber(8)
  set driverRef($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasDriverRef() => $_has(7);
  @$pb.TagNumber(8)
  void clearDriverRef() => $_clearField(8);

  @$pb.TagNumber(9)
  VehicleBus get vehicleBus => $_getN(8);
  @$pb.TagNumber(9)
  set vehicleBus(VehicleBus value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasVehicleBus() => $_has(8);
  @$pb.TagNumber(9)
  void clearVehicleBus() => $_clearField(9);
}

class CommandResult extends $pb.GeneratedMessage {
  factory CommandResult({
    CommandType? type,
    $core.bool? ok,
    CommandError? errorCode,
    $core.String? message,
  }) {
    final result = CommandResult._();
    if (type != null) result.type = type;
    if (ok != null) result.ok = ok;
    if (errorCode != null) result.errorCode = errorCode;
    if (message != null) result.message = message;
    return result;
  }

  CommandResult._();

  factory CommandResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommandResult()..mergeFromBuffer(data, registry);
  factory CommandResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommandResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommandResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: CommandResult.$_createMessage)
    ..aE<CommandType>(1, _omitFieldNames ? '' : 'type',
        enumValues: CommandType.values)
    ..aOB(2, _omitFieldNames ? '' : 'ok')
    ..aE<CommandError>(3, _omitFieldNames ? '' : 'errorCode',
        enumValues: CommandError.values)
    ..aOS(4, _omitFieldNames ? '' : 'message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommandResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommandResult copyWith(void Function(CommandResult) updates) =>
      super.copyWith((message) => updates(message as CommandResult))
          as CommandResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CommandResult() / CommandResult.new instead')
  static CommandResult create() => CommandResult._();
  static $pb.GeneratedMessage $_createMessage() => CommandResult._();
  @$core.override
  CommandResult createEmptyInstance() => CommandResult._();
  @$core.pragma('dart2js:noInline')
  static CommandResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CommandResult>(
          CommandResult.$_createMessage);
  static CommandResult? _defaultInstance;

  @$pb.TagNumber(1)
  CommandType get type => $_getN(0);
  @$pb.TagNumber(1)
  set type(CommandType value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasType() => $_has(0);
  @$pb.TagNumber(1)
  void clearType() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get ok => $_getBF(1);
  @$pb.TagNumber(2)
  set ok($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOk() => $_has(1);
  @$pb.TagNumber(2)
  void clearOk() => $_clearField(2);

  @$pb.TagNumber(3)
  CommandError get errorCode => $_getN(2);
  @$pb.TagNumber(3)
  set errorCode(CommandError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasErrorCode() => $_has(2);
  @$pb.TagNumber(3)
  void clearErrorCode() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get message => $_getSZ(3);
  @$pb.TagNumber(4)
  set message($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessage() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessage() => $_clearField(4);
}

/// Phone / simulator -> backend (never over BLE).
class TelemetryBatch extends $pb.GeneratedMessage {
  factory TelemetryBatch({
    $core.String? deviceId,
    $core.String? driverId,
    $fixnum.Int64? clockOffsetMs,
    $core.int? seqEpoch,
    $core.Iterable<Summary>? summaries,
    $core.Iterable<Event>? events,
    $core.String? gateway,
    $core.int? bootId,
  }) {
    final result = TelemetryBatch._();
    if (deviceId != null) result.deviceId = deviceId;
    if (driverId != null) result.driverId = driverId;
    if (clockOffsetMs != null) result.clockOffsetMs = clockOffsetMs;
    if (seqEpoch != null) result.seqEpoch = seqEpoch;
    if (summaries != null) result.summaries.addAll(summaries);
    if (events != null) result.events.addAll(events);
    if (gateway != null) result.gateway = gateway;
    if (bootId != null) result.bootId = bootId;
    return result;
  }

  TelemetryBatch._();

  factory TelemetryBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TelemetryBatch()..mergeFromBuffer(data, registry);
  factory TelemetryBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TelemetryBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TelemetryBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: TelemetryBatch.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'deviceId')
    ..aOS(2, _omitFieldNames ? '' : 'driverId')
    ..aInt64(3, _omitFieldNames ? '' : 'clockOffsetMs')
    ..aI(4, _omitFieldNames ? '' : 'seqEpoch', fieldType: $pb.PbFieldType.OU3)
    ..pPM<Summary>(5, _omitFieldNames ? '' : 'summaries',
        subBuilder: Summary.$_createMessage)
    ..pPM<Event>(6, _omitFieldNames ? '' : 'events',
        subBuilder: Event.$_createMessage)
    ..aOS(7, _omitFieldNames ? '' : 'gateway')
    ..aI(8, _omitFieldNames ? '' : 'bootId', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TelemetryBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TelemetryBatch copyWith(void Function(TelemetryBatch) updates) =>
      super.copyWith((message) => updates(message as TelemetryBatch))
          as TelemetryBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TelemetryBatch() / TelemetryBatch.new instead')
  static TelemetryBatch create() => TelemetryBatch._();
  static $pb.GeneratedMessage $_createMessage() => TelemetryBatch._();
  @$core.override
  TelemetryBatch createEmptyInstance() => TelemetryBatch._();
  @$core.pragma('dart2js:noInline')
  static TelemetryBatch getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TelemetryBatch>(
          TelemetryBatch.$_createMessage);
  static TelemetryBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get deviceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set deviceId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeviceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeviceId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get driverId => $_getSZ(1);
  @$pb.TagNumber(2)
  set driverId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDriverId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDriverId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get clockOffsetMs => $_getI64(2);
  @$pb.TagNumber(3)
  set clockOffsetMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClockOffsetMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearClockOffsetMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get seqEpoch => $_getIZ(3);
  @$pb.TagNumber(4)
  set seqEpoch($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSeqEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearSeqEpoch() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<Summary> get summaries => $_getList(4);

  @$pb.TagNumber(6)
  $pb.PbList<Event> get events => $_getList(5);

  @$pb.TagNumber(7)
  $core.String get gateway => $_getSZ(6);
  @$pb.TagNumber(7)
  set gateway($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasGateway() => $_has(6);
  @$pb.TagNumber(7)
  void clearGateway() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get bootId => $_getIZ(7);
  @$pb.TagNumber(8)
  set bootId($core.int value) => $_setUnsignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasBootId() => $_has(7);
  @$pb.TagNumber(8)
  void clearBootId() => $_clearField(8);
}

class IngestAck extends $pb.GeneratedMessage {
  factory IngestAck({
    $core.int? ackedEventSeq,
    $core.int? ackedSummarySeq,
  }) {
    final result = IngestAck._();
    if (ackedEventSeq != null) result.ackedEventSeq = ackedEventSeq;
    if (ackedSummarySeq != null) result.ackedSummarySeq = ackedSummarySeq;
    return result;
  }

  IngestAck._();

  factory IngestAck.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      IngestAck()..mergeFromBuffer(data, registry);
  factory IngestAck.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      IngestAck()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'IngestAck',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'fleetpulse.v1'),
      createEmptyInstance: IngestAck.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'ackedEventSeq',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'ackedSummarySeq',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  IngestAck clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  IngestAck copyWith(void Function(IngestAck) updates) =>
      super.copyWith((message) => updates(message as IngestAck)) as IngestAck;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use IngestAck() / IngestAck.new instead')
  static IngestAck create() => IngestAck._();
  static $pb.GeneratedMessage $_createMessage() => IngestAck._();
  @$core.override
  IngestAck createEmptyInstance() => IngestAck._();
  @$core.pragma('dart2js:noInline')
  static IngestAck getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<IngestAck>(IngestAck.$_createMessage);
  static IngestAck? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get ackedEventSeq => $_getIZ(0);
  @$pb.TagNumber(1)
  set ackedEventSeq($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAckedEventSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearAckedEventSeq() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get ackedSummarySeq => $_getIZ(1);
  @$pb.TagNumber(2)
  set ackedSummarySeq($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAckedSummarySeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearAckedSummarySeq() => $_clearField(2);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
