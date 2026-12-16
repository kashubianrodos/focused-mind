/// Muse 2 Bluetooth LE protocol: UUIDs, commands and packet decoding.
///
/// The protocol is the public one documented by the open-source muse-js
/// project (MIT). Everything that depends on the band's firmware lives in
/// this file (add-muse-2-headband design D2).
library;

import 'dart:convert';
import 'dart:typed_data';

/// GATT service the Muse advertises and serves (16-bit `0xFE8D`).
const String museServiceUuid = 'fe8d';

String _char(String prefix) => '$prefix-4c4d-454d-96be-f03bac821358';

/// Commands are written here; status replies notify here.
final String museControlUuid = _char('273e0001');

/// Battery and other telemetry, about once every 1–2 seconds.
final String museTelemetryUuid = _char('273e000b');

/// The four EEG channels, in [MuseChannel] order.
final List<String> museEegUuids = [
  _char('273e0003'), // TP9
  _char('273e0004'), // AF7
  _char('273e0005'), // AF8
  _char('273e0006'), // TP10
];

/// The Muse 2's EEG electrodes, in the order of [museEegUuids].
enum MuseChannel { tp9, af7, af8, tp10 }

/// EEG sampling rate of the Muse 2.
const int museSamplingRate = 256;

/// Samples per EEG notification and channel.
const int museSamplesPerPacket = 12;

/// Halt streaming.
const String museHalt = 'h';

/// Preset 51, the one the Muse app sets on a Muse 2: the four EEG channels
/// at 256 Hz without AUX, with the PPG sensor on (its data is not read).
const String musePreset = 'p51';

/// Start (or resume) streaming.
const String museStart = 'd';

/// Ask for status (replied as JSON fragments on the control characteristic).
const String museStatus = 's';

/// Encodes a command for the control characteristic: a length byte, the
/// ASCII command and a newline (`d` → `[2, 0x64, 0x0a]`).
Uint8List encodeMuseCommand(String command) {
  final body = ascii.encode('$command\n');
  return Uint8List.fromList([body.length, ...body]);
}

/// One EEG notification of one channel.
class MuseEegPacket {
  const MuseEegPacket(this.sequence, this.microvolts);

  /// 16-bit packet counter; wraps at 65536.
  final int sequence;

  /// [museSamplesPerPacket] samples in microvolts.
  final List<double> microvolts;
}

/// Raw 12-bit value of an EEG sample at the rails (no contact or saturated).
const int museRawMax = 0xfff;

/// Microvolts per raw 12-bit step; raw 0x800 is 0 µV.
const double museMicrovoltsPerStep = 0.48828125;

/// Decodes one EEG notification: a big-endian 16-bit sequence number and
/// 12 samples packed as 12-bit unsigned values (18 bytes).
MuseEegPacket decodeMuseEeg(List<int> bytes) {
  if (bytes.length < 2 + museSamplesPerPacket * 3 ~/ 2) {
    throw FormatException('Muse EEG packet too short: ${bytes.length} bytes');
  }
  final sequence = (bytes[0] << 8) | bytes[1];
  final out = <double>[];
  for (var i = 2; out.length < museSamplesPerPacket; i += 3) {
    final a = (bytes[i] << 4) | (bytes[i + 1] >> 4);
    final b = ((bytes[i + 1] & 0x0f) << 8) | bytes[i + 2];
    out
      ..add(museMicrovoltsPerStep * (a - 0x800))
      ..add(museMicrovoltsPerStep * (b - 0x800));
  }
  return MuseEegPacket(sequence, out);
}

/// One telemetry notification.
class MuseTelemetry {
  const MuseTelemetry({
    required this.sequence,
    required this.batteryPercent,
    required this.fuelGaugeMillivolts,
    required this.temperature,
  });

  final int sequence;
  final double batteryPercent;
  final double fuelGaugeMillivolts;
  final int temperature;
}

/// Decodes a telemetry notification: big-endian 16-bit fields for sequence,
/// battery (÷512 = percent), fuel gauge (×2.2 = mV), ADC voltage and
/// temperature.
MuseTelemetry decodeMuseTelemetry(List<int> bytes) {
  if (bytes.length < 10) {
    throw FormatException('Muse telemetry too short: ${bytes.length} bytes');
  }
  int u16(int i) => (bytes[i] << 8) | bytes[i + 1];
  return MuseTelemetry(
    sequence: u16(0),
    batteryPercent: u16(2) / 512,
    fuelGaugeMillivolts: u16(4) * 2.2,
    temperature: u16(8),
  );
}

/// Collects the control characteristic's replies. Each notification starts
/// with a length byte followed by that many ASCII characters; together they
/// form JSON objects such as `{"rc":0,"bp":82,...}`.
class MuseControlReader {
  final _buffer = StringBuffer();

  /// Adds a notification and returns every complete JSON object it closed.
  List<Map<String, Object?>> add(List<int> bytes) {
    if (bytes.isEmpty) return const [];
    final n = bytes[0].clamp(0, bytes.length - 1);
    _buffer.write(ascii.decode(bytes.sublist(1, 1 + n), allowInvalid: true));
    final text = _buffer.toString();
    final out = <Map<String, Object?>>[];
    var start = text.indexOf('{');
    var consumed = 0;
    while (start >= 0) {
      final end = text.indexOf('}', start);
      if (end < 0) break;
      try {
        final decoded = jsonDecode(text.substring(start, end + 1));
        if (decoded is Map<String, Object?>) out.add(decoded);
      } on FormatException {
        // Not a complete object; skip it.
      }
      consumed = end + 1;
      start = text.indexOf('{', consumed);
    }
    _buffer
      ..clear()
      ..write(text.substring(consumed));
    return out;
  }
}
