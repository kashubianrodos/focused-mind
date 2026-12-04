import 'dart:io';

/// One notification from a probe capture in `test/headband/fixtures/`.
class MuseCaptureLine {
  const MuseCaptureLine(this.ms, this.tag, this.bytes);

  /// Milliseconds since the capture started.
  final int ms;

  /// `eeg0`..`eeg3` (TP9, AF7, AF8, TP10), `tel` or `ctl`.
  final String tag;
  final List<int> bytes;

  /// The EEG channel index for `eegN`, otherwise null.
  int? get eegChannel =>
      tag.startsWith('eeg') ? int.parse(tag.substring(3)) : null;
}

/// Reads a capture such as `muse2_worn.txt`, skipping `#` comments.
List<MuseCaptureLine> readMuseCapture(String name) {
  final lines = File('test/headband/fixtures/$name').readAsLinesSync();
  return [
    for (final l in lines)
      if (l.trim().isNotEmpty && !l.startsWith('#'))
        () {
          final parts = l.trim().split(' ');
          final hex = parts[2];
          return MuseCaptureLine(int.parse(parts[0]), parts[1], [
            for (var i = 0; i < hex.length; i += 2)
              int.parse(hex.substring(i, i + 2), radix: 16),
          ]);
        }(),
  ];
}
