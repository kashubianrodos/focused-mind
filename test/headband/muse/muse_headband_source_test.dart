import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/headband_source.dart';
import 'package:focused_mind/headband/models.dart';
import 'package:focused_mind/headband/muse/muse_ble.dart';
import 'package:focused_mind/headband/muse/muse_headband_source.dart';
import 'package:focused_mind/headband/muse/muse_protocol.dart';
import 'package:focused_mind/headband/muse/signal_contact_estimator.dart';

import 'fake_muse_ble.dart';
import 'fixture.dart';

const muse = DeviceInfo(
  name: 'Muse-9260',
  serialNumber: '9260',
  address: 'dev-1',
  family: HeadbandFamily.muse2,
);

/// An EEG packet of [seq] with every raw sample at [raw] (12-bit).
List<int> eegPacket(int seq, {int raw = 0x800}) {
  final hi = raw >> 4;
  final mid = ((raw & 0x0f) << 4) | (raw >> 8);
  final lo = raw & 0xff;
  return [
    seq >> 8,
    seq & 0xff,
    for (var i = 0; i < 6; i++) ...[hi, mid, lo],
  ];
}

/// An EEG packet of [seq] carrying 12 raw samples.
List<int> eegPacketOf(int seq, List<int> raws) => [
  seq >> 8,
  seq & 0xff,
  for (var i = 0; i < 12; i += 2) ...[
    raws[i] >> 4,
    ((raws[i] & 0x0f) << 4) | (raws[i + 1] >> 8),
    raws[i + 1] & 0xff,
  ],
];

/// Telemetry with the battery at [percent].
List<int> telemetry(int percent) {
  final b = percent * 512;
  return [0, 1, b >> 8, b & 0xff, 0, 0, 0, 0, 0, 0];
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeMuseBle ble;
  late MuseHeadbandSource source;

  setUp(() {
    ble = FakeMuseBle();
    source = MuseHeadbandSource(() => ble);
  });

  tearDown(() => source.dispose());

  /// Connects to [muse]: the link comes up and a first packet arrives.
  Future<void> connect() async {
    final done = source.connect(muse);
    await flush();
    ble.connections.last.add(true);
    await flush();
    ble.notify(museTelemetryUuid, telemetry(80));
    await done;
  }

  void sendAllChannels(int seq, {int raw = 0x800}) {
    for (final uuid in museEegUuids) {
      ble.notify(uuid, eegPacket(seq, raw: raw));
    }
  }

  /// Sends [seconds] of 200 µV 50 Hz hum on every channel.
  void sendHum({int seconds = 2}) {
    final packets = seconds * museSamplingRate ~/ museSamplesPerPacket;
    for (var seq = 1; seq <= packets; seq++) {
      final raws = [
        for (var i = 0; i < museSamplesPerPacket; i++)
          0x800 +
              (200 /
                      0.48828125 *
                      math.sin(
                        2 *
                            math.pi *
                            50 *
                            ((seq - 1) * museSamplesPerPacket + i) /
                            museSamplingRate,
                      ))
                  .round(),
      ];
      for (final uuid in museEegUuids) {
        ble.notify(uuid, eegPacketOf(seq, raws));
      }
    }
  }

  group('scan', () {
    test('lists Muse devices by name with the suffix as serial', () async {
      final lists = <List<DeviceInfo>>[];
      final sub = source.scan().listen(lists.add);
      await flush();
      ble.scanController
        ..add(const MuseAdvert(id: 'dev-1', name: 'Muse-9260'))
        ..add(const MuseAdvert(id: 'dev-1', name: 'Muse-9260'))
        ..add(const MuseAdvert(id: 'x', name: 'Other'));
      await flush();
      expect(lists.first, isEmpty);
      expect(lists, hasLength(2), reason: 'repeats and non-Muse ignored');
      expect(lists.last.single.name, 'Muse-9260');
      expect(lists.last.single.serialNumber, '9260');
      expect(lists.last.single.address, 'dev-1');
      expect(lists.last.single.family, HeadbandFamily.muse2);
      await sub.cancel();
    });

    test('runs one Bluetooth scan per scan and stops it', () async {
      final sub = source.scan().listen((_) {});
      await flush();
      expect(ble.scans, 1);
      await source.stopScan();
      await flush();
      expect(ble.scanCancelled, isTrue);
      await sub.cancel();
    });

    for (final (status, problem) in [
      (MuseBleStatus.poweredOff, BluetoothProblem.poweredOff),
      (MuseBleStatus.unauthorized, BluetoothProblem.permissionDenied),
      (MuseBleStatus.unsupported, BluetoothProblem.unavailable),
    ]) {
      test('reports ${status.name} as $problem', () async {
        ble.currentStatus = status;
        Object? error;
        var done = false;
        source.scan().listen(
          (_) {},
          onError: (Object e) => error = e,
          onDone: () => done = true,
        );
        await flush();
        await flush();
        expect(
          error,
          isA<BluetoothUnavailableException>().having(
            (e) => e.problem,
            'problem',
            problem,
          ),
        );
        expect(done, isTrue);
        expect(ble.scans, 0);
      });
    }

    test('waits for Bluetooth to leave the unknown state', () async {
      ble.currentStatus = MuseBleStatus.unknown;
      final sub = source.scan().listen((_) {});
      await flush();
      expect(ble.scans, 0);
      ble.statusController.add(MuseBleStatus.ready);
      await flush();
      await flush();
      expect(ble.scans, 1);
      await sub.cancel();
    });
  });

  group('connect', () {
    test('writes h, p51, d and completes on the first packet', () async {
      var connected = false;
      final done = source.connect(muse).then((_) => connected = true);
      await flush();
      expect(ble.connectedIds, ['dev-1']);
      ble.connections.last.add(true);
      await flush();
      expect(ble.commands, [museHalt, musePreset, museStart]);
      expect(connected, isFalse, reason: 'no packet yet');
      sendAllChannels(1);
      await done;
      expect(connected, isTrue);
    });

    test('fails when the link drops before data arrives', () async {
      final done = source.connect(muse);
      await flush();
      ble.connections.last.add(false);
      await expectLater(done, throwsStateError);
    });

    test('reports the battery from telemetry', () async {
      final battery = <int>[];
      source.battery.listen(battery.add);
      await connect();
      await flush();
      expect(battery, [80]);
    });
  });

  group('modes', () {
    test('signal mode emits EEG batches in volts', () async {
      final batches = <List<EegSample>>[];
      source.signal.listen(batches.add);
      await connect();
      await source.setMode(StreamMode.signal);
      sendAllChannels(1, raw: 0x800 + 20); // 20 steps = 9.765625 µV
      await flush();
      expect(batches.single, hasLength(museSamplesPerPacket));
      expect(batches.single.first.o1, closeTo(9.765625e-6, 1e-12));
      expect(source.samplingRate, 256);
    });

    test('signal mode removes mains hum', () async {
      final samples = <EegSample>[];
      source.signal.listen(samples.addAll);
      await connect();
      await source.setMode(StreamMode.signal);
      sendHum();
      await flush();
      final lastSecond = samples.sublist(samples.length - museSamplingRate);
      final hum = SignalContactEstimator.amplitudeAt(
        [for (final s in lastSecond) s.t3 * 1e6],
        50,
        museSamplingRate,
      );
      expect(hum, lessThan(2));
    });

    test('resistance mode judges the unfiltered hum as poor', () async {
      final reports = <ContactReport>[];
      source.resistance.listen(reports.add);
      await connect();
      await source.setMode(StreamMode.resistance);
      sendHum();
      await flush();
      expect(reports, isNotEmpty);
      expect(reports.last[Electrode.t4], ContactQuality.poor);
    });

    test('idle mode emits nothing', () async {
      final batches = <List<EegSample>>[];
      source.signal.listen(batches.add);
      await connect();
      sendAllChannels(1);
      await flush();
      expect(batches, isEmpty);
    });

    test('resistance mode emits a contact report per second', () async {
      final reports = <ContactReport>[];
      source.resistance.listen(reports.add);
      await connect();
      await source.setMode(StreamMode.resistance);
      // 22 packets of 12 samples > 256 samples; a flat line is poor.
      for (var seq = 1; seq <= 22; seq++) {
        sendAllChannels(seq);
      }
      await flush();
      expect(reports, hasLength(1));
      expect(reports.single[Electrode.o1], ContactQuality.poor);
    });
  });

  group('link', () {
    test('a dropped link emits false and releases the connection', () async {
      final links = <bool>[];
      source.linkChanges.listen(links.add);
      await connect();
      ble.connections.last.add(false);
      await flush();
      expect(links, [true, false]);
      expect(ble.disconnects, 1);
    });

    test('reconnect resumes streaming', () async {
      final batches = <List<EegSample>>[];
      source.signal.listen(batches.add);
      await connect();
      await source.setMode(StreamMode.signal);
      ble.connections.last.add(false);
      await flush();

      final again = source.connect(muse);
      await flush();
      expect(ble.connectedIds, ['dev-1', 'dev-1']);
      ble.connections.last.add(true);
      await flush();
      sendAllChannels(500);
      await again;
      await source.setMode(StreamMode.signal);
      sendAllChannels(501);
      await flush();
      expect(batches, isNotEmpty);
    });

    test('disconnect halts the band and closes the link', () async {
      await connect();
      await source.disconnect();
      expect(ble.commands.last, museHalt);
      expect(ble.disconnects, 1);
    });
  });

  test('replays a captured session into contact reports', () async {
    final reports = <ContactReport>[];
    source.resistance.listen(reports.add);
    await connect();
    await source.setMode(StreamMode.resistance);
    for (final l in readMuseCapture('muse2_worn.txt')) {
      final ch = l.eegChannel;
      if (ch != null) ble.notify(museEegUuids[ch], l.bytes);
    }
    await flush();
    expect(reports.length, greaterThanOrEqualTo(9));
    expect(reports.where((r) => r.allAtLeastFair), isNotEmpty);
  });
}
