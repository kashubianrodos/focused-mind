/// Device-independent types shared by every [HeadbandSource].
library;

/// One EEG sample of a band's four electrodes, in volts.
///
/// The fields are slots named after the BrainBit electrodes. Other bands map
/// their electrodes onto them so the bipolar pairs stay temporal against
/// non-temporal on each side ([HeadbandFamilyElectrodes.electrodeNames]):
/// Muse 2 puts AF7 in `o1`, AF8 in `o2`, TP9 in `t3` and TP10 in `t4`.
class EegSample {
  const EegSample(this.o1, this.o2, this.t3, this.t4);

  final double o1;
  final double o2;
  final double t3;
  final double t4;
}

/// The four electrode slots of an [EegSample]; see
/// [HeadbandFamilyElectrodes] for what each slot is on a given band.
enum Electrode { o1, o2, t3, t4 }

enum ContactQuality { good, fair, poor }

/// Resistance thresholds from design D4; tuned against real Mindo data.
const double goodContactMaxOhms = 500e3;
const double fairContactMaxOhms = 2e6;

/// Maps a measured electrode resistance to a [ContactQuality].
///
/// The SDK reports infinity (and sometimes NaN) until skin contact is made,
/// both of which are poor.
ContactQuality contactQualityFromOhms(double ohms) {
  if (ohms.isNaN || ohms.isInfinite || ohms < 0) return ContactQuality.poor;
  if (ohms < goodContactMaxOhms) return ContactQuality.good;
  if (ohms < fairContactMaxOhms) return ContactQuality.fair;
  return ContactQuality.poor;
}

/// Per-electrode contact quality, measured outside a session.
class ContactReport {
  const ContactReport(this.byElectrode);

  ContactReport.fromOhms({
    required double o1,
    required double o2,
    required double t3,
    required double t4,
  }) : byElectrode = {
         Electrode.o1: contactQualityFromOhms(o1),
         Electrode.o2: contactQualityFromOhms(o2),
         Electrode.t3: contactQualityFromOhms(t3),
         Electrode.t4: contactQualityFromOhms(t4),
       };

  final Map<Electrode, ContactQuality> byElectrode;

  ContactQuality operator [](Electrode e) =>
      byElectrode[e] ?? ContactQuality.poor;

  /// True when no electrode is poor (the calibration gate).
  bool get allAtLeastFair =>
      Electrode.values.every((e) => this[e] != ContactQuality.poor);

  Iterable<Electrode> get poorElectrodes =>
      Electrode.values.where((e) => this[e] == ContactQuality.poor);
}

enum HeadbandConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

/// The device families this app supports.
enum HeadbandFamily {
  /// neurosdk2 `SensorLEHeadband` (11). The tested Mindo reports BrainBit
  /// Black instead (see [brainBit]).
  headband,

  /// Original BrainBit (`SensorLEBrainBit`, 3) and BrainBit Black
  /// (`SensorLEBrainBitBlack`, 4), which Mindo reports itself as.
  brainBit,

  /// BrainBit 2 (`SensorLEBrainBit2`, 18).
  brainBit2,

  /// The in-app simulator.
  simulated,

  /// Interaxon Muse 2, over its own Bluetooth LE protocol.
  muse2,
}

/// Electrode names per band (add-muse-2-headband design D4).
extension HeadbandFamilyElectrodes on HeadbandFamily {
  /// Short names of the electrodes in each slot, e.g. `AF7` for Muse `o1`.
  Map<Electrode, String> get electrodeNames => switch (this) {
    HeadbandFamily.muse2 => const {
      Electrode.o1: 'AF7',
      Electrode.o2: 'AF8',
      Electrode.t3: 'TP9',
      Electrode.t4: 'TP10',
    },
    _ => const {
      Electrode.o1: 'O1',
      Electrode.o2: 'O2',
      Electrode.t3: 'T3',
      Electrode.t4: 'T4',
    },
  };

  /// Name and position of an electrode, for the contact view.
  String electrodeLabel(Electrode e) {
    final where = switch ((this, e)) {
      (HeadbandFamily.muse2, Electrode.o1) => 'left forehead',
      (HeadbandFamily.muse2, Electrode.o2) => 'right forehead',
      (HeadbandFamily.muse2, Electrode.t3) => 'left ear',
      (HeadbandFamily.muse2, Electrode.t4) => 'right ear',
      (_, Electrode.o1) => 'back left',
      (_, Electrode.o2) => 'back right',
      (_, Electrode.t3) => 'left temple',
      (_, Electrode.t4) => 'right temple',
    };
    return '${electrodeNames[e]} ($where)';
  }
}

/// A headband found by a scan, and what is remembered for quick reconnect.
class DeviceInfo {
  const DeviceInfo({
    required this.name,
    required this.serialNumber,
    required this.address,
    required this.family,
    this.model = 0,
  });

  final String name;
  final String serialNumber;
  final String address;
  final HeadbandFamily family;
  final int model;

  Map<String, Object> toJson() => {
    'name': name,
    'serialNumber': serialNumber,
    'address': address,
    'family': family.name,
    'model': model,
  };

  static DeviceInfo? fromJson(Map<String, Object?> json) {
    final family = HeadbandFamily.values
        .where((f) => f.name == json['family'])
        .firstOrNull;
    if (family == null) return null;
    return DeviceInfo(
      name: json['name'] as String? ?? '',
      serialNumber: json['serialNumber'] as String? ?? '',
      address: json['address'] as String? ?? '',
      family: family,
      model: json['model'] as int? ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DeviceInfo &&
      other.address == address &&
      other.serialNumber == serialNumber &&
      other.family == family;

  @override
  int get hashCode => Object.hash(address, serialNumber, family);
}

/// Why a scan could not run, with guidance for the user.
enum BluetoothProblem { poweredOff, permissionDenied, unavailable }

class BluetoothUnavailableException implements Exception {
  const BluetoothUnavailableException(this.problem, [this.detail = '']);

  final BluetoothProblem problem;
  final String detail;

  String get guidance => switch (problem) {
    BluetoothProblem.poweredOff =>
      'Bluetooth is turned off. Turn it on in Control Center or '
          'System Settings › Bluetooth, then scan again.',
    BluetoothProblem.permissionDenied =>
      'Focused Mind needs Bluetooth access to find your headband. '
          'Allow it in System Settings › Privacy & Security › Bluetooth, '
          'then scan again.',
    BluetoothProblem.unavailable =>
      'Bluetooth is not available right now. Check that it is on and that '
          'Focused Mind is allowed to use it in System Settings › Privacy & '
          'Security › Bluetooth.',
  };

  @override
  String toString() => 'BluetoothUnavailableException($problem, $detail)';
}

/// Low-battery warning level from the headband-connection spec.
const int lowBatteryPercent = 15;
