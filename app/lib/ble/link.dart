import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

import '../gen/config.dart';
import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';

/// The FleetPulse GATT service of one module (spec §6.11) over
/// flutter_reactive_ble: connect, MTU, DeviceInfo, subscriptions, commands.
class ModuleLink {
  ModuleLink(this.ble, this.deviceId);

  final FlutterReactiveBle ble;
  final String deviceId;

  static final service = Uuid.parse(protocol.ble.uuids.service);
  static final _info = Uuid.parse(protocol.ble.uuids.deviceInfo);
  static final _summaries = Uuid.parse(protocol.ble.uuids.summaryStream);
  static final _events = Uuid.parse(protocol.ble.uuids.eventStream);
  static final _command = Uuid.parse(protocol.ble.uuids.command);
  static final _status = Uuid.parse(protocol.ble.uuids.outboxStatus);

  QualifiedCharacteristic _ch(Uuid id) =>
      QualifiedCharacteristic(serviceId: service, characteristicId: id, deviceId: deviceId);

  /// Connection updates; cancel the subscription to disconnect.
  Stream<ConnectionStateUpdate> connect() => ble.connectToDevice(
    id: deviceId,
    servicesWithCharacteristicsToDiscover: {
      service: [_info, _summaries, _events, _command, _status],
    },
    connectionTimeout: Duration(milliseconds: gateway.ble.connectTimeoutMs),
  );

  Future<int> requestMtu() => ble.requestMtu(deviceId: deviceId, mtu: protocol.ble.mtu.preferred);

  /// DeviceInfo plus the wall-clock interval of the read (for the clock anchor).
  Future<(DeviceInfo, int, int)> readInfo() async {
    final start = DateTime.now().millisecondsSinceEpoch;
    final raw = await ble.readCharacteristic(_ch(_info));
    final end = DateTime.now().millisecondsSinceEpoch;
    return (DeviceInfo.fromBuffer(raw), start, end);
  }

  Stream<Event> events() => ble.subscribeToCharacteristic(_ch(_events)).map(Event.fromBuffer);
  Stream<Summary> summaries() => ble.subscribeToCharacteristic(_ch(_summaries)).map(Summary.fromBuffer);
  Stream<OutboxStatus> status() => ble.subscribeToCharacteristic(_ch(_status)).map(OutboxStatus.fromBuffer);

  /// Write a command and read its result (spec §6.12).
  Future<CommandResult> command(Command c) async {
    await ble.writeCharacteristicWithResponse(_ch(_command), value: c.writeToBuffer());
    return CommandResult.fromBuffer(await ble.readCharacteristic(_ch(_command)));
  }

  Future<CommandResult> timeSync() =>
      command(Command(type: CommandType.CMD_TIME_SYNC, epochMs: Int64(DateTime.now().millisecondsSinceEpoch)));

  Future<CommandResult> ack(int eventsUpTo, int summariesUpTo) =>
      command(Command(type: CommandType.CMD_ACK, eventsUpTo: eventsUpTo, summariesUpTo: summariesUpTo));
}
