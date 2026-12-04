import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/models.dart';
import 'package:focused_mind/headband/muse/muse_protocol.dart';
import 'package:focused_mind/headband/muse/muse_sample_assembler.dart';
import 'package:focused_mind/headband/muse/signal_contact_estimator.dart';

import 'fixture.dart';

const rate = museSamplingRate;

/// Gaussian noise with standard deviation [sd] µV.
List<double> noise(double sd, {int seed = 1}) {
  final r = math.Random(seed);
  return [
    for (var i = 0; i < rate; i++)
      sd *
          math.sqrt(-2 * math.log(1 - r.nextDouble())) *
          math.cos(2 * math.pi * r.nextDouble()),
  ];
}

List<double> hum(double amplitude, {double hz = 50}) => [
  for (var i = 0; i < rate; i++)
    amplitude * math.sin(2 * math.pi * hz * i / rate),
];

List<double> plus(List<double> a, List<double> b) => [
  for (var i = 0; i < a.length; i++) a[i] + b[i],
];

ContactQuality judge(List<double> uv) => SignalContactEstimator.judge(uv, rate);

/// Replays a capture and returns the contact reports.
List<ContactReport> replay(String name) {
  final assembler = MuseSampleAssembler();
  final contact = SignalContactEstimator(samplingRate: rate);
  final out = <ContactReport>[];
  for (final l in readMuseCapture(name)) {
    final ch = l.eegChannel;
    if (ch == null) continue;
    out.addAll(
      contact.add(
        assembler.add(MuseChannel.values[ch], decodeMuseEeg(l.bytes)),
      ),
    );
  }
  return out;
}

/// Share of reports in which [e] is at least fair.
double shareAtLeastFair(List<ContactReport> reports, Electrode e) =>
    reports.where((r) => r[e] != ContactQuality.poor).length / reports.length;

void main() {
  group('judge', () {
    test('10 µV EEG-like noise is good', () {
      expect(judge(noise(10)), ContactQuality.good);
    });

    test('60 µV noise is fair', () {
      expect(judge(noise(60)), ContactQuality.fair);
    });

    test('a little mains hum on skin is fair', () {
      expect(judge(plus(noise(15), hum(15))), ContactQuality.fair);
    });

    test('strong mains hum (off the skin) is poor, at 50 and 60 Hz', () {
      expect(judge(plus(noise(10), hum(150))), ContactQuality.poor);
      expect(judge(plus(noise(10), hum(150, hz: 60))), ContactQuality.poor);
    });

    test('a flat line is poor', () {
      expect(judge(List.filled(rate, 12.0)), ContactQuality.poor);
    });

    test('a railed signal is poor', () {
      expect(
        judge([for (var i = 0; i < rate; i++) i.isEven ? 999.5 : -1000]),
        ContactQuality.poor,
      );
    });

    test('movement (large spread) is poor', () {
      expect(judge(noise(300)), ContactQuality.poor);
    });
  });

  test('reports once per second, per electrode', () {
    final c = SignalContactEstimator(samplingRate: rate);
    final good = noise(10);
    final lifted = plus(noise(10, seed: 2), hum(150));
    final samples = [
      for (var i = 0; i < rate; i++)
        // AF7 (o1) lifted; the others on skin.
        EegSample(
          lifted[i] * 1e-6,
          good[i] * 1e-6,
          good[i] * 1e-6,
          good[i] * 1e-6,
        ),
    ];
    expect(c.add(samples.sublist(0, 100)), isEmpty);
    final reports = c.add(samples.sublist(100));
    expect(reports, hasLength(1));
    expect(reports.single[Electrode.o1], ContactQuality.poor);
    for (final e in [Electrode.o2, Electrode.t3, Electrode.t4]) {
      expect(reports.single[e], ContactQuality.good);
    }
  });

  group('captured from the Muse 2', () {
    test('partial contact: AF7 on skin, the others off', () {
      final r = replay('muse2_partial_contact.txt');
      expect(r.length, greaterThanOrEqualTo(9));
      expect(shareAtLeastFair(r, Electrode.o1), greaterThanOrEqualTo(0.8));
      for (final e in [Electrode.o2, Electrode.t3, Electrode.t4]) {
        expect(shareAtLeastFair(r, e), lessThanOrEqualTo(0.2), reason: '$e');
      }
    });

    test('forehead contact: AF7 and AF8 on skin, TP9 and TP10 off', () {
      final r = replay('muse2_forehead_contact.txt');
      for (final e in [Electrode.o1, Electrode.o2]) {
        expect(shareAtLeastFair(r, e), greaterThanOrEqualTo(0.8), reason: '$e');
      }
      for (final e in [Electrode.t3, Electrode.t4]) {
        expect(shareAtLeastFair(r, e), lessThanOrEqualTo(0.2), reason: '$e');
      }
    });

    test('worn: every electrode good or fair most of the time', () {
      final r = replay('muse2_worn.txt');
      for (final e in Electrode.values) {
        expect(shareAtLeastFair(r, e), greaterThanOrEqualTo(0.7), reason: '$e');
      }
      final allFair = r.where((x) => x.allAtLeastFair).length / r.length;
      expect(allFair, greaterThanOrEqualTo(0.6));
    });
  });
}
