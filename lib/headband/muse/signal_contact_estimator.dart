import 'dart:math' as math;

import '../models.dart';

/// Contact quality per electrode from the EEG signal itself, for bands that
/// cannot measure electrode resistance (Muse 2; add-muse-2-headband design
/// D5).
///
/// Each 1 s window of each electrode is judged by:
/// - mains hum: the larger of the 50 Hz and 60 Hz amplitudes. An electrode
///   off the skin picks up 100 µV or more; on skin it is a few µV.
/// - spread (standard deviation): over [movementMicrovolts] means movement.
/// - flat (no signal) or railed (saturated) samples.
class SignalContactEstimator {
  SignalContactEstimator({required this.samplingRate});

  final int samplingRate;

  /// Hum below this is good contact.
  static const double goodHumMicrovolts = 5;

  /// Hum at or above this is poor contact.
  static const double poorHumMicrovolts = 40;

  /// Spread above this is movement (poor); good contact also needs a spread
  /// at most [goodSpreadMicrovolts].
  static const double movementMicrovolts = 200;
  static const double goodSpreadMicrovolts = 50;

  /// Spread below this is a flat line (poor).
  static const double flatMicrovolts = 1;

  /// Samples beyond this magnitude count as railed; more than
  /// [maxRailedShare] of them is poor.
  static const double railMicrovolts = 960;
  static const double maxRailedShare = 0.1;

  final _window = <EegSample>[];

  /// Adds samples and returns a report for every full 1 s window they close.
  List<ContactReport> add(List<EegSample> samples) {
    final out = <ContactReport>[];
    for (final s in samples) {
      _window.add(s);
      if (_window.length == samplingRate) {
        out.add(_judge());
        _window.clear();
      }
    }
    return out;
  }

  void reset() => _window.clear();

  ContactReport _judge() => ContactReport({
    for (final e in Electrode.values)
      e: judge([for (final s in _window) _slot(s, e) * 1e6], samplingRate),
  });

  static double _slot(EegSample s, Electrode e) => switch (e) {
    Electrode.o1 => s.o1,
    Electrode.o2 => s.o2,
    Electrode.t3 => s.t3,
    Electrode.t4 => s.t4,
  };

  /// Judges one window of one electrode, in microvolts.
  static ContactQuality judge(List<double> uv, int samplingRate) {
    final n = uv.length;
    final mean = uv.reduce((a, b) => a + b) / n;
    final centred = [for (final v in uv) v - mean];
    final spread = math.sqrt(centred.fold<double>(0, (a, v) => a + v * v) / n);
    final railed = uv.where((v) => v.abs() >= railMicrovolts).length / n;
    final hum = math.max(
      amplitudeAt(centred, 50, samplingRate),
      amplitudeAt(centred, 60, samplingRate),
    );
    if (railed > maxRailedShare ||
        spread < flatMicrovolts ||
        spread > movementMicrovolts ||
        hum >= poorHumMicrovolts) {
      return ContactQuality.poor;
    }
    if (hum < goodHumMicrovolts && spread <= goodSpreadMicrovolts) {
      return ContactQuality.good;
    }
    return ContactQuality.fair;
  }

  /// Amplitude of the [hz] component of [x] (single-bin DFT).
  static double amplitudeAt(List<double> x, double hz, int samplingRate) {
    var re = 0.0;
    var im = 0.0;
    final w = 2 * math.pi * hz / samplingRate;
    for (var i = 0; i < x.length; i++) {
      re += x[i] * math.cos(w * i);
      im -= x[i] * math.sin(w * i);
    }
    return 2 * math.sqrt(re * re + im * im) / x.length;
  }
}
