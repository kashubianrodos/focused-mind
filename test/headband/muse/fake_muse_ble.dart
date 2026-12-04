import 'dart:async';

import 'package:focused_mind/headband/muse/muse_ble.dart';

/// A [MuseBle] driven by the test.
class FakeMuseBle implements MuseBle {
  final statusController = StreamController<MuseBleStatus>.broadcast();
  MuseBleStatus currentStatus = MuseBleStatus.ready;

  final scanController = StreamController<MuseAdvert>.broadcast();
  int scans = 0;
  bool scanCancelled = false;

  /// One controller per connect call, newest last.
  final connections = <StreamController<bool>>[];
  final connectedIds = <String>[];
  int disconnects = 0;

  /// Command text written to the control characteristic, in order.
  final commands = <String>[];

  final _notify = <String, StreamController<List<int>>>{};

  @override
  Stream<MuseBleStatus> get status async* {
    yield currentStatus;
    yield* statusController.stream;
  }

  @override
  Stream<MuseAdvert> scan() {
    scans++;
    scanCancelled = false;
    late final StreamController<MuseAdvert> c;
    StreamSubscription<MuseAdvert>? sub;
    c = StreamController<MuseAdvert>(
      onListen: () => sub = scanController.stream.listen(c.add),
      onCancel: () {
        scanCancelled = true;
        return sub?.cancel();
      },
    );
    return c.stream;
  }

  @override
  Stream<bool> connect(String id, {required Duration timeout}) {
    connectedIds.add(id);
    final c = StreamController<bool>(onCancel: () => disconnects++);
    connections.add(c);
    return c.stream;
  }

  @override
  Future<void> write(String id, String characteristic, List<int> bytes) async {
    commands.add(String.fromCharCodes(bytes.sublist(1, bytes.length - 1)));
  }

  @override
  Stream<List<int>> subscribe(String id, String characteristic) =>
      (_notify[characteristic] ??= StreamController<List<int>>.broadcast())
          .stream;

  /// Sends a notification on [characteristic], if anyone subscribed.
  void notify(String characteristic, List<int> bytes) =>
      _notify[characteristic]?.add(bytes);
}
