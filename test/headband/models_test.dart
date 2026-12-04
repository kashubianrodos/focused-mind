import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/models.dart';

void main() {
  group('contactQualityFromOhms', () {
    test('below 500 kΩ is good', () {
      expect(contactQualityFromOhms(0), ContactQuality.good);
      expect(contactQualityFromOhms(499e3), ContactQuality.good);
    });

    test('500 kΩ up to 2 MΩ is fair', () {
      expect(contactQualityFromOhms(500e3), ContactQuality.fair);
      expect(contactQualityFromOhms(1.99e6), ContactQuality.fair);
    });

    test('2 MΩ and above, infinity, NaN and negatives are poor', () {
      expect(contactQualityFromOhms(2e6), ContactQuality.poor);
      expect(contactQualityFromOhms(double.infinity), ContactQuality.poor);
      expect(contactQualityFromOhms(double.nan), ContactQuality.poor);
      expect(contactQualityFromOhms(-1), ContactQuality.poor);
    });
  });

  group('ContactReport', () {
    test('calibration gate needs every electrode at least fair', () {
      final ok = ContactReport.fromOhms(
        o1: 100e3,
        o2: 1e6,
        t3: 200e3,
        t4: 300e3,
      );
      expect(ok.allAtLeastFair, isTrue);
      expect(ok.poorElectrodes, isEmpty);

      final bad = ContactReport.fromOhms(
        o1: 100e3,
        o2: double.infinity,
        t3: 200e3,
        t4: 300e3,
      );
      expect(bad.allAtLeastFair, isFalse);
      expect(bad.poorElectrodes, [Electrode.o2]);
    });
  });

  group('DeviceInfo', () {
    test('round-trips through JSON', () {
      const d = DeviceInfo(
        name: 'Mindo',
        serialNumber: '123',
        address: 'AA:BB',
        family: HeadbandFamily.headband,
        model: 4,
      );
      expect(DeviceInfo.fromJson(d.toJson()), d);
    });

    test('unknown family is rejected', () {
      expect(DeviceInfo.fromJson({'family': 'toaster'}), isNull);
    });
  });

  group('electrode names', () {
    test('BrainBit-family bands use O1, O2, T3, T4', () {
      for (final f in [
        HeadbandFamily.headband,
        HeadbandFamily.brainBit,
        HeadbandFamily.brainBit2,
        HeadbandFamily.simulated,
      ]) {
        expect(f.electrodeNames.values, ['O1', 'O2', 'T3', 'T4']);
        expect(f.electrodeLabel(Electrode.o1), 'O1 (back left)');
        expect(f.electrodeLabel(Electrode.t4), 'T4 (right temple)');
      }
    });

    test('Muse 2 maps AF7, AF8, TP9, TP10 onto o1, o2, t3, t4', () {
      final f = HeadbandFamily.muse2;
      expect(f.electrodeNames, {
        Electrode.o1: 'AF7',
        Electrode.o2: 'AF8',
        Electrode.t3: 'TP9',
        Electrode.t4: 'TP10',
      });
      expect(f.electrodeLabel(Electrode.o1), 'AF7 (left forehead)');
      expect(f.electrodeLabel(Electrode.o2), 'AF8 (right forehead)');
      expect(f.electrodeLabel(Electrode.t3), 'TP9 (left ear)');
      expect(f.electrodeLabel(Electrode.t4), 'TP10 (right ear)');
    });
  });

  test('a Muse 2 device survives the JSON round trip', () {
    const d = DeviceInfo(
      name: 'Muse-9260',
      serialNumber: '9260',
      address: '19A882B5-2C3A-8520-8B58-B1106DBCC3C7',
      family: HeadbandFamily.muse2,
    );
    final back = DeviceInfo.fromJson(d.toJson());
    expect(back, d);
    expect(back!.name, 'Muse-9260');
  });
}
