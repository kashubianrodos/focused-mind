import 'package:flutter_test/flutter_test.dart';
import 'package:focused_mind/headband/models.dart';
import 'package:focused_mind/headband/muse/muse_protocol.dart';
import 'package:focused_mind/headband/muse/muse_sample_assembler.dart';

import 'fixture.dart';

/// A packet whose samples are all [value] µV.
MuseEegPacket packet(int seq, double value) =>
    MuseEegPacket(seq, List.filled(museSamplesPerPacket, value));

/// Channel values in µV per channel index (TP9, AF7, AF8, TP10).
const values = [1.0, 2.0, 3.0, 4.0];

void main() {
  test('emits a sequence once all four channels have it', () {
    final a = MuseSampleAssembler();
    for (final ch in [MuseChannel.af8, MuseChannel.tp9, MuseChannel.af7]) {
      expect(a.add(ch, packet(10, values[ch.index])), isEmpty);
    }
    final out = a.add(MuseChannel.tp10, packet(10, values[3]));
    expect(out, hasLength(museSamplesPerPacket));
  });

  test('maps AF7, AF8, TP9, TP10 to o1, o2, t3, t4 in volts', () {
    final a = MuseSampleAssembler();
    late List<EegSample> out;
    for (final ch in MuseChannel.values) {
      out = a.add(ch, packet(0, values[ch.index]));
    }
    final s = out.first;
    expect(s.o1, closeTo(2e-6, 1e-12)); // AF7
    expect(s.o2, closeTo(3e-6, 1e-12)); // AF8
    expect(s.t3, closeTo(1e-6, 1e-12)); // TP9
    expect(s.t4, closeTo(4e-6, 1e-12)); // TP10
  });

  test('handles interleaved arrival across sequences', () {
    final a = MuseSampleAssembler();
    final out = <EegSample>[];
    // Sequence 6 starts arriving before 5 is complete.
    out
      ..addAll(a.add(MuseChannel.tp9, packet(5, 1)))
      ..addAll(a.add(MuseChannel.af7, packet(5, 2)))
      ..addAll(a.add(MuseChannel.tp9, packet(6, 1)))
      ..addAll(a.add(MuseChannel.af8, packet(5, 3)))
      ..addAll(a.add(MuseChannel.af7, packet(6, 2)))
      ..addAll(a.add(MuseChannel.tp10, packet(5, 4)))
      ..addAll(a.add(MuseChannel.af8, packet(6, 3)))
      ..addAll(a.add(MuseChannel.tp10, packet(6, 4)));
    expect(out, hasLength(2 * museSamplesPerPacket));
    expect(a.filledPackets, 0);
  });

  test('fills a packet one channel lost with its last value', () {
    final a = MuseSampleAssembler();
    final out = <EegSample>[];
    for (final ch in MuseChannel.values) {
      out.addAll(a.add(ch, packet(0, values[ch.index])));
    }
    // Sequence 1: AF7 is lost; the others arrive with new values.
    for (final ch in [MuseChannel.tp9, MuseChannel.af8, MuseChannel.tp10]) {
      out.addAll(a.add(ch, packet(1, 10)));
    }
    // Sequence 2 arrives on every channel, so AF7 has moved past 1.
    for (final ch in MuseChannel.values) {
      out.addAll(a.add(ch, packet(2, 20)));
    }
    expect(out, hasLength(3 * museSamplesPerPacket));
    expect(a.filledPackets, 1);
    final seq1 = out[museSamplesPerPacket];
    expect(seq1.o1, closeTo(2e-6, 1e-12)); // AF7 repeated from sequence 0
    expect(seq1.t3, closeTo(10e-6, 1e-12));
  });

  test('restarts after a gap longer than about a second', () {
    final a = MuseSampleAssembler();
    for (final ch in MuseChannel.values) {
      a.add(ch, packet(100, 1));
    }
    // Only TP9 of 101 arrives, then the link stalls for 2 s.
    a.add(MuseChannel.tp9, packet(101, 1));
    final out = <EegSample>[];
    for (final ch in MuseChannel.values) {
      out.addAll(a.add(ch, packet(150, 5)));
    }
    expect(a.restarts, 1);
    expect(out, hasLength(museSamplesPerPacket));
    expect(out.first.t3, closeTo(5e-6, 1e-12));
  });

  test('wraps around at sequence 65535', () {
    final a = MuseSampleAssembler();
    final out = <EegSample>[];
    for (final seq in [65534, 65535, 0, 1]) {
      for (final ch in MuseChannel.values) {
        out.addAll(a.add(ch, packet(seq, 1)));
      }
    }
    expect(out, hasLength(4 * museSamplesPerPacket));
    expect(a.restarts, 0);
  });

  test('replays every captured packet without gaps', () {
    for (final name in [
      'muse2_partial_contact.txt',
      'muse2_forehead_contact.txt',
      'muse2_worn.txt',
    ]) {
      final a = MuseSampleAssembler();
      var samples = 0;
      final perChannel = List.filled(4, 0);
      for (final l in readMuseCapture(name)) {
        final ch = l.eegChannel;
        if (ch == null) continue;
        perChannel[ch]++;
        samples += a.add(MuseChannel.values[ch], decodeMuseEeg(l.bytes)).length;
      }
      final fewest = perChannel.reduce((x, y) => x < y ? x : y);
      final most = perChannel.reduce((x, y) => x > y ? x : y);
      // The capture can start partway through a sequence, so its first
      // packet may miss a channel and be filled once.
      expect(a.filledPackets, lessThanOrEqualTo(1), reason: name);
      expect(a.restarts, 0, reason: name);
      // Sequences cut off at either end of the capture are filled or held
      // back, so the count lies between the shortest and longest channel.
      expect(
        samples,
        inInclusiveRange((fewest - 1) * 12, most * 12),
        reason: name,
      );
    }
  });
}
