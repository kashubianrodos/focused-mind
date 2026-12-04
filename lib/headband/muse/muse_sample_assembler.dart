import '../models.dart';
import 'muse_protocol.dart';

/// Lines up the four Muse EEG channels into [EegSample]s (design D3).
///
/// The channels notify separately but share sequence numbers. A sequence is
/// emitted once all four channels have it. If one channel skipped a sequence
/// that the others delivered, that channel's last value is repeated for it,
/// so the sample count (and the raw timestamps) stay right. A gap longer
/// than [maxFillPackets] is not filled: the partial data is dropped and
/// assembly restarts at the newest sequence.
///
/// Slots follow design D4: AF7 → `o1`, AF8 → `o2`, TP9 → `t3`, TP10 → `t4`.
class MuseSampleAssembler {
  MuseSampleAssembler({
    this.maxFillPackets = museSamplingRate ~/ museSamplesPerPacket,
  });

  /// Longest run of missing packets that is filled in; about 1 s by default.
  final int maxFillPackets;

  /// Packets repeated from the previous value because one channel lost them.
  int filledPackets = 0;

  /// Times the stream restarted after a gap too long to fill.
  int restarts = 0;

  final _buckets = <int, List<List<double>?>>{};
  final _last = List<double>.filled(4, 0);
  int? _next;

  /// Forgets everything, e.g. after a reconnect.
  void reset() {
    _buckets.clear();
    _next = null;
  }

  /// Adds one packet of [channel] and returns the samples it completed.
  List<EegSample> add(MuseChannel channel, MuseEegPacket packet) {
    final next = _next ??= packet.sequence;
    final ahead = _diff(packet.sequence, next);
    if (ahead < 0) return const []; // Late duplicate or already filled.
    if (ahead > maxFillPackets + 2) {
      restarts++;
      _buckets.clear();
      _next = packet.sequence;
    }
    (_buckets[packet.sequence] ??= List.filled(4, null))[channel.index] =
        packet.microvolts;
    return _drain();
  }

  List<EegSample> _drain() {
    final out = <EegSample>[];
    while (true) {
      final next = _next!;
      final bucket = _buckets[next];
      final complete = bucket != null && bucket.every((c) => c != null);
      if (!complete) {
        // Fill only when every channel has moved past this sequence: a
        // channel that delivered a later packet has skipped this one.
        final newest = _newestPerChannel();
        if (!newest.every((n) => n != null && _diff(n, next) > 0)) break;
        filledPackets++;
      }
      final b = bucket ?? List<List<double>?>.filled(4, null);
      for (var i = 0; i < museSamplesPerPacket; i++) {
        double value(int ch) {
          final v = b[ch]?[i] ?? _last[ch];
          _last[ch] = v;
          return v * 1e-6;
        }

        final tp9 = value(MuseChannel.tp9.index);
        final af7 = value(MuseChannel.af7.index);
        final af8 = value(MuseChannel.af8.index);
        final tp10 = value(MuseChannel.tp10.index);
        out.add(EegSample(af7, af8, tp9, tp10));
      }
      _buckets.remove(next);
      _next = (next + 1) & 0xffff;
    }
    return out;
  }

  List<int?> _newestPerChannel() {
    final newest = List<int?>.filled(4, null);
    for (final MapEntry(key: seq, value: chans) in _buckets.entries) {
      for (var ch = 0; ch < 4; ch++) {
        if (chans[ch] == null) continue;
        final n = newest[ch];
        if (n == null || _diff(seq, n) > 0) newest[ch] = seq;
      }
    }
    return newest;
  }

  /// `a − b` on the 16-bit sequence circle, in −32768..32767.
  static int _diff(int a, int b) => ((a - b + 0x8000) & 0xffff) - 0x8000;
}
