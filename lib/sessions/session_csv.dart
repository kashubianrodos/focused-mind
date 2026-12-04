import 'dart:io';

import '../focus/focus_state.dart';
import '../focus/session_kind.dart';
import '../headband/models.dart';
import 'raw_signal.dart';
import 'session_models.dart';

/// Builds the CSV files a session exports to (session-export spec,
/// design D5).
abstract final class SessionCsv {
  static const timelineHeader = [
    'elapsed_s',
    'time',
    'focus_score',
    'focus_state',
    'scale_zone',
    'theta_pct',
    'alpha_pct',
    'beta_pct',
    'gap',
    'feedback_mode',
    'mark',
    'session_type',
  ];

  /// One row per second of [record]'s timeline; unavailable values are
  /// empty cells, and several marks in one second are joined with `;`.
  static String timeline(SessionRecord record) {
    final marks = <int, List<String>>{};
    for (final m in record.marks) {
      (marks[m.second] ??= []).add(_markName(m.kind));
    }
    final start = record.summary.startedAt;
    final kind = record.summary.kind;
    final out = StringBuffer()..write(_row(timelineHeader));
    for (final p in record.timeline) {
      final r = p.rhythms;
      out.write(
        _row([
          '${p.second}',
          _localIso(start.add(Duration(seconds: p.second))),
          _num(p.score),
          _stateName(p.state, kind),
          p.zone?.name ?? '',
          _num(r?.theta),
          _num(r?.alpha),
          _num(r?.beta),
          p.gap ? '1' : '0',
          p.mode.name,
          (marks[p.second] ?? const []).join(';'),
          kind.name,
        ]),
      );
    }
    return out.toString();
  }

  /// In meditation sessions the recorded states mean calm and restless
  /// (meditation-sessions spec, design D2/D6).
  static String _stateName(FocusState state, SessionKind kind) =>
      switch ((kind, state)) {
        (SessionKind.meditation, FocusState.focused) => 'calm',
        (SessionKind.meditation, FocusState.distracted) => 'restless',
        _ => state.name,
      };

  /// Raw CSV header for a session recorded with [family], electrodes in
  /// slot order (o1, o2, t3, t4): `t_s,o1_uv,o2_uv,t3_uv,t4_uv` for
  /// BrainBit-family bands, `t_s,af7_uv,af8_uv,tp9_uv,tp10_uv` for Muse 2.
  static List<String> rawHeader(HeadbandFamily family) => [
    't_s',
    for (final e in Electrode.values)
      '${family.electrodeNames[e]!.toLowerCase()}_uv',
  ];

  /// Streams a raw recording ([RawSignalFormat]) to [out] as CSV: seconds
  /// since tracking start (6 decimals, so 250 Hz and 256 Hz steps never
  /// round to the same value) and the four electrodes in microvolts
  /// (3 decimals), named after [family]. Batches are converted as they are
  /// read, so long recordings are never held in memory.
  static Future<void> rawSignal(
    File raw,
    IOSink out, {
    HeadbandFamily family = HeadbandFamily.headband,
  }) async {
    out.write(_row(rawHeader(family)));
    await for (final batch in readRawRecords(raw)) {
      final text = StringBuffer();
      for (var i = 0; i < batch.length; i += RawSignalFormat.valuesPerRecord) {
        text
          ..write(batch[i].toStringAsFixed(6))
          ..write(',')
          ..write((batch[i + 1] * 1e6).toStringAsFixed(3))
          ..write(',')
          ..write((batch[i + 2] * 1e6).toStringAsFixed(3))
          ..write(',')
          ..write((batch[i + 3] * 1e6).toStringAsFixed(3))
          ..write(',')
          ..write((batch[i + 4] * 1e6).toStringAsFixed(3))
          ..write('\r\n');
      }
      out.write(text);
    }
  }

  static String _markName(MarkKind kind) => switch (kind) {
    MarkKind.drop => 'drop',
    MarkKind.recovery => 'recovery',
    MarkKind.gapStart => 'gap_start',
    MarkKind.gapEnd => 'gap_end',
  };

  static String _num(double? v) => v == null ? '' : v.toStringAsFixed(1);

  /// ISO 8601 local time to the second, e.g. `2026-11-11T09:00:05`.
  static String _localIso(DateTime t) =>
      t.toLocal().toIso8601String().substring(0, 19);

  /// One CSV line (RFC 4180: quoted when needed, CRLF ending).
  static String row(List<String> cells) => _row(cells);

  static String _row(List<String> cells) =>
      '${cells.map(_quote).join(',')}\r\n';

  static String _quote(String cell) {
    if (!cell.contains(RegExp('[",\r\n]'))) return cell;
    return '"${cell.replaceAll('"', '""')}"';
  }
}
