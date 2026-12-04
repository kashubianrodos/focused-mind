import 'dart:async';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

import '../models.dart';
import 'muse_protocol.dart';

/// Bluetooth state as the Muse source needs it.
enum MuseBleStatus {
  unknown,
  ready,
  poweredOff,
  unauthorized,
  unsupported,
  locationServicesDisabled,
}

/// The [BluetoothProblem] behind a status, or null when scanning can go on.
BluetoothProblem? bluetoothProblemFor(MuseBleStatus status) => switch (status) {
  MuseBleStatus.unknown || MuseBleStatus.ready => null,
  MuseBleStatus.poweredOff => BluetoothProblem.poweredOff,
  MuseBleStatus.unauthorized => BluetoothProblem.permissionDenied,
  MuseBleStatus.unsupported ||
  MuseBleStatus.locationServicesDisabled => BluetoothProblem.unavailable,
};

/// A Muse found by a scan.
class MuseAdvert {
  const MuseAdvert({required this.id, required this.name});

  /// Platform device id (a UUID on iOS, a MAC address on Android).
  final String id;
  final String name;
}

/// The few Bluetooth LE operations the Muse source uses, so it can be tested
/// without a radio (add-muse-2-headband design D1).
abstract interface class MuseBle {
  /// Current status first, then changes.
  Stream<MuseBleStatus> get status;

  /// Devices advertising the Muse service, as they are seen (repeats
  /// allowed). Cancelling the subscription stops the scan.
  Stream<MuseAdvert> scan();

  /// Connects and emits `true` once connected with services discovered, and
  /// `false` when the link drops. Cancelling the subscription disconnects.
  Stream<bool> connect(String id, {required Duration timeout});

  /// Writes without response (the Muse control characteristic accepts only
  /// that).
  Future<void> write(String id, String characteristic, List<int> bytes);

  Stream<List<int>> subscribe(String id, String characteristic);
}

/// [MuseBle] on `flutter_reactive_ble`.
class ReactiveMuseBle implements MuseBle {
  ReactiveMuseBle([FlutterReactiveBle? ble])
    : _ble = ble ?? FlutterReactiveBle();

  final FlutterReactiveBle _ble;

  static final _service = Uuid.parse(museServiceUuid);

  // statusStream replays the current status to each new listener.
  @override
  Stream<MuseBleStatus> get status => _ble.statusStream.map(_map);

  static MuseBleStatus _map(BleStatus s) => switch (s) {
    BleStatus.unknown => MuseBleStatus.unknown,
    BleStatus.ready => MuseBleStatus.ready,
    BleStatus.poweredOff => MuseBleStatus.poweredOff,
    BleStatus.unauthorized => MuseBleStatus.unauthorized,
    BleStatus.unsupported => MuseBleStatus.unsupported,
    BleStatus.locationServicesDisabled =>
      MuseBleStatus.locationServicesDisabled,
  };

  @override
  Stream<MuseAdvert> scan() => _ble
      .scanForDevices(withServices: [_service], scanMode: ScanMode.lowLatency)
      .map((d) => MuseAdvert(id: d.id, name: d.name));

  @override
  Stream<bool> connect(String id, {required Duration timeout}) async* {
    await for (final u in _ble.connectToDevice(
      id: id,
      connectionTimeout: timeout,
    )) {
      switch (u.connectionState) {
        case DeviceConnectionState.connected:
          await _ble.discoverAllServices(id);
          yield true;
        case DeviceConnectionState.disconnected:
          yield false;
        case DeviceConnectionState.connecting:
        case DeviceConnectionState.disconnecting:
          break;
      }
    }
  }

  QualifiedCharacteristic _qc(String id, String c) => QualifiedCharacteristic(
    serviceId: _service,
    characteristicId: Uuid.parse(c),
    deviceId: id,
  );

  @override
  Future<void> write(String id, String characteristic, List<int> bytes) =>
      _ble.writeCharacteristicWithoutResponse(
        _qc(id, characteristic),
        value: bytes,
      );

  @override
  Stream<List<int>> subscribe(String id, String characteristic) =>
      _ble.subscribeToCharacteristic(_qc(id, characteristic));
}
