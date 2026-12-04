import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/muse/muse_protocol.dart';

import 'fixture.dart';

void main() {
  group('encodeMuseCommand', () {
    test('prefixes the length and appends a newline', () {
      expect(encodeMuseCommand('d'), [2, 0x64, 0x0a]);
      expect(encodeMuseCommand('p21'), [4, 0x70, 0x32, 0x31, 0x0a]);
    });
  });

  group('decodeMuseEeg', () {
    test('decodes a captured packet', () {
      final bytes = readMuseCapture('muse2_partial_contact.txt')
          .firstWhere((l) => l.tag == 'eeg0')
          .bytes;
      final p = decodeMuseEeg(bytes);
      expect(p.sequence, 2670);
      expect(p.microvolts, hasLength(museSamplesPerPacket));
      // Raw 2193, 2387, 2092, 1662 around the 2048 midpoint.
      expect(p.microvolts.take(4), [
        70.80078125,
        165.52734375,
        21.484375,
        -188.4765625,
      ]);
    });

    test('maps the 12-bit range to about ±1000 µV', () {
      final top = decodeMuseEeg([0, 0, ...List.filled(18, 0xff)]);
      final bottom = decodeMuseEeg([0, 0, ...List.filled(18, 0x00)]);
      expect(top.microvolts.first, 999.51171875);
      expect(bottom.microvolts.first, -1000);
    });

    test('rejects a short packet', () {
      expect(() => decodeMuseEeg([0, 1, 2]), throwsFormatException);
    });

    test('every captured packet decodes, in sequence, within range', () {
      for (final name in [
        'muse2_partial_contact.txt',
        'muse2_forehead_contact.txt',
        'muse2_worn.txt',
      ]) {
        final lines = readMuseCapture(name);
        for (var ch = 0; ch < 4; ch++) {
          final packets = [
            for (final l in lines)
              if (l.eegChannel == ch) decodeMuseEeg(l.bytes),
          ];
          expect(packets.length, greaterThan(200), reason: '$name ch$ch');
          for (var i = 1; i < packets.length; i++) {
            expect(
              packets[i].sequence,
              (packets[i - 1].sequence + 1) & 0xffff,
              reason: '$name ch$ch packet $i',
            );
          }
          for (final p in packets) {
            for (final v in p.microvolts) {
              expect(v.abs(), lessThanOrEqualTo(1000));
            }
          }
        }
      }
    });
  });

  test('decodeMuseTelemetry reads the battery', () {
    final tel = readMuseCapture('muse2_worn.txt')
        .firstWhere((l) => l.tag == 'tel');
    final t = decodeMuseTelemetry(tel.bytes);
    expect(t.sequence, 37);
    expect(t.batteryPercent, 95.0);
    expect(t.fuelGaugeMillivolts, closeTo(3284.6, 0.01));
  });

  group('MuseControlReader', () {
    List<int> chunk(String s) => [s.length, ...s.codeUnits];

    test('joins JSON split across notifications', () {
      final r = MuseControlReader();
      expect(r.add(chunk('{"hn":"Muse-92')), isEmpty);
      expect(r.add(chunk('60","bp":95,"rc":0}')), [
        {'hn': 'Muse-9260', 'bp': 95, 'rc': 0},
      ]);
    });

    test('returns several objects from one notification', () {
      final r = MuseControlReader();
      expect(r.add(chunk('{"rc":0}{"rc":1}')), [
        {'rc': 0},
        {'rc': 1},
      ]);
    });

    test('ignores padding after the declared length', () {
      final r = MuseControlReader();
      expect(r.add([8, ...'{"rc":0}'.codeUnits, 0, 0, 0]), [
        {'rc': 0},
      ]);
    });
  });
}
