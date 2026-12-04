// Throwaway probe for the Muse 2 protocol spike (add-muse-2-headband task 2).
// Run with `flutter run -t lib/main_muse_probe.dart`. Deleted in task 2.3.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:path_provider/path_provider.dart';

import 'headband/ffi/ffi_neurosdk_api.dart';
import 'headband/models.dart';
import 'headband/muse/muse_protocol.dart';
import 'headband/neurosdk_headband_source.dart';

File? _file;

/// Prints and appends to Documents/muse_probe.log, which is copied off the
/// phone with `xcrun devicectl device copy from`.
void out(String line) {
  debugPrint(line);
  _file?.writeAsStringSync(
    '${DateTime.now().toIso8601String()} $line\n',
    mode: FileMode.append,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationDocumentsDirectory();
  _file = File('${dir.path}/muse_probe.log');
  runApp(const MaterialApp(home: ProbePage()));
}

class ProbePage extends StatefulWidget {
  const ProbePage({super.key});

  @override
  State<ProbePage> createState() => _ProbePageState();
}

class _ProbePageState extends State<ProbePage> {
  final _ble = FlutterReactiveBle();
  final _found = <String, DiscoveredDevice>{};
  final _log = <String>[];
  final _subs = <StreamSubscription<Object?>>[];
  StreamSubscription<DiscoveredDevice>? _scan;
  StreamSubscription<ConnectionStateUpdate>? _conn;
  BleStatus _status = BleStatus.unknown;

  // Stats.
  final _packets = List.filled(4, 0);
  final _lastSeq = List<int?>.filled(4, null);
  final _gaps = List.filled(4, 0);
  final _min = List.filled(4, double.infinity);
  final _max = List.filled(4, double.negativeInfinity);
  double? _battery;
  String _rates = '';
  Timer? _tick;

  // Hex capture.
  bool _capturing = false;
  int _captureStartMs = 0;
  int _captured = 0;

  // neurosdk2 side scan (task 2.2).
  NeuroSdkHeadbandSource? _neuro;
  StreamSubscription<List<DeviceInfo>>? _neuroScan;
  List<DeviceInfo> _neuroFound = const [];

  void log(String s) {
    out('MUSEPROBE $s');
    setState(() {
      _log.insert(0, s);
      if (_log.length > 200) _log.removeLast();
    });
  }

  @override
  void initState() {
    super.initState();
    _subs.add(
      _ble.statusStream.listen((s) {
        setState(() => _status = s);
        log('BLE status $s');
      }),
    );
  }

  void _startScan() {
    _scan?.cancel();
    _found.clear();
    log('scan start (no service filter)');
    _scan = _ble.scanForDevices(withServices: const []).listen((d) {
      final isMuse =
          d.name.toLowerCase().startsWith('muse') ||
          d.serviceUuids.contains(Uuid.parse(museServiceUuid));
      if (!isMuse) return;
      if (!_found.containsKey(d.id)) {
        log(
          'found ${d.name} id=${d.id} rssi=${d.rssi} '
          'services=${d.serviceUuids}',
        );
      }
      setState(() => _found[d.id] = d);
    }, onError: (Object e) => log('scan error $e'));
  }

  QualifiedCharacteristic _qc(String deviceId, String char) =>
      QualifiedCharacteristic(
        serviceId: Uuid.parse(museServiceUuid),
        characteristicId: Uuid.parse(char),
        deviceId: deviceId,
      );

  Future<void> _connect(DiscoveredDevice d) async {
    await _scan?.cancel();
    log('connecting ${d.name}');
    _conn = _ble
        .connectToDevice(
          id: d.id,
          connectionTimeout: const Duration(seconds: 20),
        )
        .listen((u) async {
          log('connection ${u.connectionState} ${u.failure ?? ''}');
          if (u.connectionState == DeviceConnectionState.connected) {
            await _setup(d.id);
          }
        }, onError: (Object e) => log('connect error $e'));
  }

  Future<void> _setup(String id) async {
    try {
      await _ble.discoverAllServices(id);
      final services = await _ble.getDiscoveredServices(id);
      for (final s in services) {
        for (final c in s.characteristics) {
          log(
            'svc ${s.id} char ${c.id} r=${c.isReadable} '
            'w=${c.isWritableWithResponse} wnr=${c.isWritableWithoutResponse} '
            'n=${c.isNotifiable} i=${c.isIndicatable}',
          );
        }
      }
      final control = _qc(id, museControlUuid);
      final reader = MuseControlReader();
      _subs.add(
        _ble.subscribeToCharacteristic(control).listen((b) {
          for (final j in reader.add(b)) {
            log('control $j');
          }
          _hex('ctl', b);
        }),
      );
      await _send(id, museHalt);
      await _send(id, musePreset);
      _subs.add(
        _ble.subscribeToCharacteristic(_qc(id, museTelemetryUuid)).listen((b) {
          _hex('tel', b);
          final t = decodeMuseTelemetry(b);
          setState(() => _battery = t.batteryPercent);
          log(
            'telemetry battery=${t.batteryPercent.toStringAsFixed(1)}% '
            'fuel=${t.fuelGaugeMillivolts.toStringAsFixed(0)}mV temp=${t.temperature}',
          );
        }),
      );
      for (var ch = 0; ch < 4; ch++) {
        final c = ch;
        _subs.add(
          _ble.subscribeToCharacteristic(_qc(id, museEegUuids[c])).listen((b) {
            _hex('eeg$c', b);
            final p = decodeMuseEeg(b);
            _packets[c]++;
            final last = _lastSeq[c];
            if (last != null && p.sequence != (last + 1) & 0xffff) _gaps[c]++;
            _lastSeq[c] = p.sequence;
            for (final v in p.microvolts) {
              if (v < _min[c]) _min[c] = v;
              if (v > _max[c]) _max[c] = v;
            }
          }, onError: (Object e) => log('eeg$c error $e')),
        );
      }
      await _send(id, museStatus);
      await _send(id, museStart);
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        final names = MuseChannel.values.map((c) => c.name).toList();
        final line = [
          for (var c = 0; c < 4; c++)
            '${names[c]}: ${_packets[c]}/s gaps=${_gaps[c]} '
                '[${_min[c].toStringAsFixed(0)}, ${_max[c].toStringAsFixed(0)}] µV',
        ].join('\n');
        out('MUSEPROBE rates ${line.replaceAll('\n', ' | ')}');
        setState(() => _rates = line);
        for (var c = 0; c < 4; c++) {
          _packets[c] = 0;
          _min[c] = double.infinity;
          _max[c] = double.negativeInfinity;
        }
        if (_capturing &&
            DateTime.now().millisecondsSinceEpoch - _captureStartMs > 10000) {
          _capturing = false;
          out('MUSEHEX end lines=$_captured');
          log('capture done: $_captured lines');
        }
      });
    } on Object catch (e) {
      log('setup error $e');
    }
  }

  Future<void> _send(String id, String cmd) async {
    final qc = _qc(id, museControlUuid);
    try {
      await _ble.writeCharacteristicWithoutResponse(
        qc,
        value: encodeMuseCommand(cmd),
      );
      log('sent $cmd (without response)');
    } on Object catch (e) {
      log('write without response failed ($e), retrying with response');
      await _ble.writeCharacteristicWithResponse(
        qc,
        value: encodeMuseCommand(cmd),
      );
      log('sent $cmd (with response)');
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  void _hex(String tag, List<int> b) {
    if (!_capturing) return;
    final t = DateTime.now().millisecondsSinceEpoch - _captureStartMs;
    _captured++;
    out(
      'MUSEHEX $t $tag ${b.map((x) => x.toRadixString(16).padLeft(2, '0')).join()}',
    );
  }

  void _startCapture() {
    _captured = 0;
    _captureStartMs = DateTime.now().millisecondsSinceEpoch;
    _capturing = true;
    out('MUSEHEX begin');
    log('capturing 10 s of packets');
  }

  void _toggleNeuroScan() {
    if (_neuroScan != null) {
      _neuroScan!.cancel();
      _neuro?.stopScan();
      setState(() => _neuroScan = null);
      log('neurosdk2 scan stopped');
      return;
    }
    _neuro ??= NeuroSdkHeadbandSource(FfiNeuroSdkApi.new);
    log('neurosdk2 scan start');
    setState(() {
      _neuroScan = _neuro!.scan().listen((list) {
        if (list.length != _neuroFound.length) {
          log('neurosdk2 found ${list.map((d) => d.name).join(', ')}');
        }
        setState(() => _neuroFound = list);
      }, onError: (Object e) => log('neurosdk2 error $e'));
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scan?.cancel();
    _conn?.cancel();
    _neuroScan?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Muse probe · $_status')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _startScan,
                child: const Text('Scan Muse'),
              ),
              OutlinedButton(
                onPressed: _startCapture,
                child: const Text('Capture 10 s'),
              ),
              OutlinedButton(
                onPressed: _toggleNeuroScan,
                child: Text(
                  _neuroScan == null
                      ? 'Start neurosdk2 scan'
                      : 'Stop neurosdk2 scan',
                ),
              ),
            ],
          ),
          for (final d in _found.values)
            ListTile(
              title: Text(d.name),
              subtitle: Text('${d.id} · ${d.rssi} dBm'),
              onTap: () => _connect(d),
            ),
          if (_neuroFound.isNotEmpty)
            Text('neurosdk2: ${_neuroFound.map((d) => d.name).join(', ')}'),
          if (_battery != null)
            Text('Battery ${_battery!.toStringAsFixed(1)} %'),
          Text(_rates, style: const TextStyle(fontFamily: 'monospace')),
          const Divider(),
          for (final l in _log) Text(l, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}
