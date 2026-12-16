import 'dart:math' as math;

import '../models.dart';

/// One second-order IIR notch (RBJ biquad), direct form II transposed.
class _Biquad {
  _Biquad(double hz, int samplingRate, double q) {
    final w0 = 2 * math.pi * hz / samplingRate;
    final alpha = math.sin(w0) / (2 * q);
    final a0 = 1 + alpha;
    _b0 = 1 / a0;
    _b1 = -2 * math.cos(w0) / a0;
    _b2 = 1 / a0;
    _a1 = _b1;
    _a2 = (1 - alpha) / a0;
  }

  late final double _b0, _b1, _b2, _a1, _a2;
  double _s1 = 0, _s2 = 0;
  bool _primed = false;

  double process(double x) {
    if (!_primed) {
      // Start as if the first value had always been there, so a DC offset
      // passes through without a start-up transient.
      _s2 = (_b2 - _a2) * x;
      _s1 = (_b1 - _a1) * x + _s2;
      _primed = true;
    }
    final y = _b0 * x + _s1;
    _s1 = _b1 * x - _a1 * y + _s2;
    _s2 = _b2 * x - _a2 * y;
    return y;
  }

  void reset() {
    _s1 = _s2 = 0;
    _primed = false;
  }
}

/// Removes mains hum from EEG samples: a notch at 50 Hz and one at 60 Hz,
/// so it works in every country without a setting (add-muse-2-headband
/// design D7). Each notch is about 2 Hz wide ([q] 25), far above the
/// 1–30 Hz bands the scores use.
class MainsNotchFilter {
  MainsNotchFilter({
    required int samplingRate,
    List<double> frequencies = const [50, 60],
    double q = 25,
  }) : _channels = [
         for (var ch = 0; ch < 4; ch++)
           [for (final f in frequencies) _Biquad(f, samplingRate, q)],
       ];

  final List<List<_Biquad>> _channels;

  double _run(int ch, double x) {
    var y = x;
    for (final stage in _channels[ch]) {
      y = stage.process(y);
    }
    return y;
  }

  /// Filters [samples] in order; state carries over between calls.
  List<EegSample> apply(List<EegSample> samples) => [
    for (final s in samples)
      EegSample(_run(0, s.o1), _run(1, s.o2), _run(2, s.t3), _run(3, s.t4)),
  ];

  /// Forgets the filter state, e.g. after a gap in the stream.
  void reset() {
    for (final stages in _channels) {
      for (final b in stages) {
        b.reset();
      }
    }
  }
}
