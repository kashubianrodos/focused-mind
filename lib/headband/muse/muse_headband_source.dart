import 'dart:async';

import '../headband_source.dart';
import '../models.dart';
import 'muse_ble.dart';
import 'muse_protocol.dart';
import 'muse_sample_assembler.dart';
import 'notch_filter.dart';
import 'signal_contact_estimator.dart';

/// [HeadbandSource] for the Interaxon Muse 2 over its Bluetooth LE protocol
/// (add-muse-2-headband design D2). Timeouts and reconnection policy live in
/// `HeadbandConnection`, as for the other sources.
///
/// The Muse can't measure electrode resistance, so in
/// [StreamMode.resistance] it streams EEG and contact quality is derived
/// from the signal ([SignalContactEstimator]). In [StreamMode.signal] the
/// samples pass a 50/60 Hz notch ([MainsNotchFilter]) first.
class MuseHeadbandSource implements HeadbandSource {
  /// [createBle] runs on first use, so the Bluetooth plugin only starts once
  /// the user scans or connects.
  MuseHeadbandSource(
    MuseBle Function() createBle, {
    this.statusTimeout = const Duration(seconds: 3),
    this.bleConnectTimeout = const Duration(seconds: 15),
  }) : _createBle = createBle;

  final MuseBle Function() _createBle;
  MuseBle? _bleInstance;
  MuseBle get _ble => _bleInstance ??= _createBle();

  /// How long a scan waits for Bluetooth to leave the unknown state.
  final Duration statusTimeout;

  /// Timeout handed to the Bluetooth stack for one connection attempt.
  final Duration bleConnectTimeout;

  StreamController<List<DeviceInfo>>? _scan;
  DeviceInfo? _device;
  StreamMode _mode = StreamMode.idle;
  StreamSubscription<bool>? _connection;
  final _subs = <StreamSubscription<Object?>>[];
  final _assembler = MuseSampleAssembler();
  final _contact = SignalContactEstimator(samplingRate: museSamplingRate);
  final _notch = MainsNotchFilter(samplingRate: museSamplingRate);
  Completer<void>? _firstPacket;

  final _linkChanges = StreamController<bool>.broadcast();
  final _battery = StreamController<int>.broadcast();
  final _resistance = StreamController<ContactReport>.broadcast();
  final _signal = StreamController<List<EegSample>>.broadcast();

  /// The device a Muse advert describes: listed by its advertised name, with
  /// the name's suffix (`Muse-9260` → `9260`) as serial number.
  static DeviceInfo deviceFor(MuseAdvert a) => DeviceInfo(
    name: a.name,
    serialNumber: a.name.contains('-')
        ? a.name.substring(a.name.lastIndexOf('-') + 1)
        : a.name,
    address: a.id,
    family: HeadbandFamily.muse2,
  );

  @override
  Stream<List<DeviceInfo>> scan() {
    StreamSubscription<MuseAdvert>? sub;
    late final StreamController<List<DeviceInfo>> controller;
    controller = StreamController<List<DeviceInfo>>(
      onListen: () async {
        final MuseBleStatus status;
        try {
          status = await _ble.status
              .firstWhere((s) => s != MuseBleStatus.unknown)
              .timeout(statusTimeout, onTimeout: () => MuseBleStatus.unknown);
        } on Object catch (e, s) {
          if (!controller.isClosed) {
            controller
              ..addError(e, s)
              ..close();
          }
          return;
        }
        if (controller.isClosed) return;
        final problem = bluetoothProblemFor(status);
        if (problem != null) {
          controller
            ..addError(BluetoothUnavailableException(problem, status.name))
            ..close();
          return;
        }
        final found = <String, DeviceInfo>{};
        controller.add(const []);
        sub = _ble.scan().listen(
          (a) {
            if (!a.name.toLowerCase().startsWith('muse')) return;
            final d = deviceFor(a);
            if (found[a.id]?.name == d.name) return;
            found[a.id] = d;
            if (!controller.isClosed) controller.add(found.values.toList());
          },
          onError: (Object e, StackTrace s) {
            if (!controller.isClosed) controller.addError(e, s);
          },
        );
      },
      onCancel: () async {
        await sub?.cancel();
        if (identical(_scan, controller)) _scan = null;
      },
    );
    return (_scan = controller).stream;
  }

  @override
  Future<void> stopScan() async {
    final scan = _scan;
    _scan = null;
    await scan?.close();
  }

  /// Connects (or reconnects) and completes once EEG or telemetry arrives.
  @override
  Future<void> connect(DeviceInfo device) async {
    await _release();
    _device = device;
    _mode = StreamMode.idle;
    final ready = Completer<void>();
    _firstPacket = ready;
    var setUp = false;
    _connection = _ble
        .connect(device.address, timeout: bleConnectTimeout)
        .listen(
          (connected) async {
            if (connected) {
              if (setUp) return;
              setUp = true;
              try {
                await _setUp(device.address);
                _linkChanges.add(true);
              } on Object catch (e, s) {
                if (!ready.isCompleted) ready.completeError(e, s);
              }
            } else {
              if (!ready.isCompleted) {
                ready.completeError(
                  StateError('Muse disconnected while connecting'),
                );
              } else {
                _linkChanges.add(false);
              }
              unawaited(_release(keepDevice: true));
            }
          },
          onError: (Object e, StackTrace s) {
            if (!ready.isCompleted) {
              ready.completeError(e, s);
            } else {
              _linkChanges.add(false);
            }
          },
        );
    try {
      await ready.future;
    } catch (_) {
      await _release(keepDevice: true);
      rethrow;
    }
  }

  Future<void> _setUp(String id) async {
    _assembler.reset();
    _contact.reset();
    _notch.reset();
    final ble = _ble;
    _subs.add(
      ble.subscribe(id, museTelemetryUuid).listen((bytes) {
        _onAnyPacket();
        try {
          final t = decodeMuseTelemetry(bytes);
          _battery.add(t.batteryPercent.round().clamp(0, 100));
        } on FormatException {
          // Ignore a malformed notification.
        }
      }),
    );
    for (final channel in MuseChannel.values) {
      _subs.add(
        ble
            .subscribe(id, museEegUuids[channel.index])
            .listen((bytes) => _onEeg(channel, bytes)),
      );
    }
    await ble.write(id, museControlUuid, encodeMuseCommand(museHalt));
    await ble.write(id, museControlUuid, encodeMuseCommand(musePreset));
    await ble.write(id, museControlUuid, encodeMuseCommand(museStart));
  }

  void _onAnyPacket() {
    final first = _firstPacket;
    if (first != null && !first.isCompleted) first.complete();
  }

  void _onEeg(MuseChannel channel, List<int> bytes) {
    _onAnyPacket();
    final MuseEegPacket packet;
    try {
      packet = decodeMuseEeg(bytes);
    } on FormatException {
      return;
    }
    final restarts = _assembler.restarts;
    final samples = _assembler.add(channel, packet);
    if (samples.isEmpty) return;
    // A gap too long to fill breaks the filter's history.
    if (_assembler.restarts != restarts) _notch.reset();
    switch (_mode) {
      case StreamMode.idle:
        break;
      case StreamMode.resistance:
        // Unfiltered: contact quality is judged by the mains hum itself.
        _contact.add(samples).forEach(_resistance.add);
      case StreamMode.signal:
        _signal.add(_notch.apply(samples));
    }
  }

  @override
  Future<void> disconnect() async {
    final id = _device?.address;
    if (id != null && _connection != null) {
      try {
        await _ble.write(id, museControlUuid, encodeMuseCommand(museHalt));
      } on Object {
        // Already gone.
      }
    }
    await _release();
  }

  /// Streaming runs in every mode once connected; the mode only decides
  /// whether samples go to contact quality, to [signal], or nowhere.
  @override
  Future<void> setMode(StreamMode mode) async {
    if (mode != _mode) {
      _contact.reset();
      _notch.reset();
    }
    _mode = mode;
  }

  Future<void> _release({bool keepDevice = false}) async {
    final subs = [..._subs];
    _subs.clear();
    final connection = _connection;
    _connection = null;
    for (final s in subs) {
      await s.cancel();
    }
    await connection?.cancel();
    _firstPacket = null;
    if (!keepDevice) _device = null;
  }

  @override
  Stream<bool> get linkChanges => _linkChanges.stream;

  @override
  Stream<int> get battery => _battery.stream;

  @override
  Stream<ContactReport> get resistance => _resistance.stream;

  @override
  Stream<List<EegSample>> get signal => _signal.stream;

  @override
  int get samplingRate => museSamplingRate;

  @override
  Future<void> dispose() async {
    await stopScan();
    await _release();
    await Future.wait([
      _linkChanges.close(),
      _battery.close(),
      _resistance.close(),
      _signal.close(),
    ]);
  }
}
