import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/models.dart';
import 'package:focused_mind/headband/muse/muse_protocol.dart';
import 'package:focused_mind/headband/muse/notch_filter.dart';
import 'package:focused_mind/headband/muse/signal_contact_estimator.dart';

const rate = museSamplingRate;

/// [seconds] of a sine at [hz] with [uv] µV amplitude on every channel, in
/// volts, plus an optional DC [offsetUv].
List<EegSample> sine(
  double hz,
  double uv, {
  int seconds = 2,
  double offsetUv = 0,
}) => [
  for (var i = 0; i < rate * seconds; i++)
    () {
      final v = (offsetUv + uv * math.sin(2 * math.pi * hz * i / rate)) * 1e-6;
      return EegSample(v, v, v, v);
    }(),
];

/// Amplitude in µV at [hz] over the last second of channel o1.
double amplitude(List<EegSample> s, double hz) =>
    SignalContactEstimator.amplitudeAt(
      [for (final x in s.sublist(s.length - rate)) x.o1 * 1e6],
      hz,
      rate,
    );

void main() {
  test('removes 50 Hz and 60 Hz hum', () {
    for (final hz in [50.0, 60.0]) {
      final out = MainsNotchFilter(samplingRate: rate).apply(sine(hz, 200));
      expect(amplitude(out, hz), lessThan(1), reason: '$hz Hz');
    }
  });

  test('keeps the EEG bands', () {
    for (final hz in [2.0, 10.0, 20.0, 30.0]) {
      final out = MainsNotchFilter(samplingRate: rate).apply(sine(hz, 20));
      expect(amplitude(out, hz), closeTo(20, 0.5), reason: '$hz Hz');
    }
  });

  test('passes a DC offset without a start-up transient', () {
    final out = MainsNotchFilter(samplingRate: rate)
        .apply(sine(10, 0, offsetUv: 300));
    for (final s in out) {
      expect(s.t4 * 1e6, closeTo(300, 1e-6));
    }
  });

  test('keeps its state across batches', () {
    final input = sine(50, 100);
    final whole = MainsNotchFilter(samplingRate: rate).apply(input);
    final split = MainsNotchFilter(samplingRate: rate);
    final parts = [
      ...split.apply(input.sublist(0, 100)),
      ...split.apply(input.sublist(100)),
    ];
    for (var i = 0; i < whole.length; i++) {
      expect(parts[i].o2, whole[i].o2);
    }
  });
}
