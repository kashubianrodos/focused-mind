# Hardware notes

## Mindo and the BrainBit SDK

What is known without the band (from the BrainBit Neurofeedback 1.3.5 app
and the neurosdk2 1.0.21 package):

- The vendor app has a dedicated **Headband** path (`SensorLEHeadband` = 11,
  `addSignalDataCallbackHeadband`, `addResistCallbackHeadband`), but the
  tested Mindo does **not** report that family: it advertises as
  "BrainBit Black" with `SensFamily` 4 (`SensorLEBrainBitBlack`) and streams
  through the BrainBit callbacks (`addSignalDataCallbackBrainBit`,
  `addResistCallbackBrainBit`). See the table and Pairing below.
- On iOS the scanner is created and started on a helper isolate, as BrainBit's
  own plugin does from a background queue.
- The SDK frees signal buffers as soon as its callback returns, so signal
  and resistance callbacks go through a small C++ shim
  (`native/fm_shim.cpp`, built by `hook/build.dart`) that copies each batch
  before handing it to Dart.
- Loading `libneurosdk2.dylib` in the `flutter test` host blocks in its
  Bluetooth start-up (and macOS may quarantine the file), so tests never
  load it; the app loads it on the first scan.
- `HeadbandSignalData` is `{PackNum, Marker, O1, O2, T3, T4}` in volts;
  `HeadbandResistData` is `{PackNum, O1, O2, T3, T4}` in ohms.
- The macOS `libneurosdk2.dylib` in the `neurosdk2` Flutter package exports
  these functions; the package's Dart API does not expose them, so the app
  binds them itself (`lib/headband/ffi/`).

## Pairing (verified with the band)

- Mindo must be **bonded** before neurosdk2 can connect; the SDK doesn't
  bond itself. EEGWaves bonds first for any device whose name contains
  "black", and so does this app on Android (`MainActivity.kt`, LE legacy
  pairing with a consent prompt, no PIN).
- Unbonded, `createSensor` fails with "Sensor unsupported" whatever family
  is passed (3, 4 or 11).
- **macOS:** CoreBluetooth sees the band advertising (connectable) but a
  plain connect gets no answer, and macOS has no public bonding API, so the
  macOS app can't connect yet.
- The Android build links libc++ statically into `libfm_shim.so`
  (`hook/build.dart`); otherwise it fails to load ("Invalid argument(s)").

## To fill in with the real band (tasks 2.3–2.4, 7.2)

| Item | Value |
|---|---|
| Reported `SensFamily` / `SensModel` | 4 (BrainBit Black) / 0, name "BrainBit Black", `PairingRequired` = 1. Connects as family 4 with the BrainBit callbacks once bonded (verified on Android, Pixel 8). On iOS (iPhone 15) it scans, connects and reports resistance without a separate pairing step. |
| Sampling rate (`readSamplingFrequencySensor`) | _pending (expected 250 Hz)_ |
| Resistance with good contact | _pending_ |
| Resistance with poor contact | _pending_ |
| Contact thresholds used (`lib/headband/models.dart`) | good < 500 kΩ, fair < 2 MΩ (initial guess) |
| Score smoothing (EMA τ) | 3 s (initial guess) |
| Default focus threshold | 40 (initial guess, see note below) |
| Default baseline / scale span | 50 / 50 % (initial guess, see note below) |
| Scale zone bands (±1 span → 12 / 50 / 88 at baseline 50) | _pending: do the zones match how focused or relaxed it felt?_ |
| Typical theta / alpha / beta shares, eyes open, at rest | _pending_ |
| Same, during focused work | _pending (expect more beta)_ |
| False alarms in a 25-minute session | _pending_ |
| Meditation session (calm score, mirrored gauge, sound while calm, silence after concentrating, history and export type) | Works on iPhone with Mindo (2026-11-12); Calm/Restless switching near the boundary not reported as a problem |

### Note on the score scale

`EmotionalMath`'s `relAttention` and `relRelaxation` are relative to the
calibration level and one-sided: with simulated EEG, attention reads about
0 at the calibration level and about 70 at a much more focused level, while
relaxation reads up to about 300 at a much less focused one. The app uses
their difference (the focus index) and maps it with `ScoreScale`
(`lib/focus/focus_score.dart`): the calibration level scores the baseline
(default 50, adjustable in Settings) and the score saturates towards 0 and
100. The span (50 %) and the defaults must be checked against real Mindo
data in task 7.2.

### Note on rhythm shares

The estimator zeroes delta and gamma (`setZeroSpectWaves(true, 0, 1, 1, 1,
0)`), as EEGWaves does, so `readSpectralDataPercents()` gives theta, alpha
and beta shares that add up to 100. With simulated EEG, beta rises and
alpha + theta fall as focus rises. On real Mindo data, check that resting
with eyes closed raises alpha, and that dry-electrode noise doesn't inflate
beta.

## Muse 2 (verified with the band, 2026-12-04)

Tested with Muse-9260 on an iPhone 15 (iOS 27.2.1), through a throwaway
probe app; the captures are in `test/headband/fixtures/muse2_*.txt`.

- Advertises service `0xFE8D` under its name (`Muse-XXXX`) and connects in
  under a second. No bonding needed.
- Every characteristic of `0xFE8D` is notify-only except control
  (`273e0001-…`), which takes write-without-response. Commands are a length
  byte, ASCII and `\n`. `h` (halt), `p21` (preset: 4 EEG channels, no AUX),
  `s` (status) and `d` (start) each answer `{"rc":0}` on control. `s` also
  returns `hn` (name), `sn` (serial, e.g. `4104-K8UJ-9260`) and `bp`
  (battery %).
- EEG on `273e0003`–`273e0006` (TP9, AF7, AF8, TP10): a big-endian 16-bit
  sequence number shared by all four channels, then 12 samples of 12 bits.
  µV = 0.48828125 × (raw − 2048). 256 Hz, so 21–22 notifications a second
  per channel; no gaps seen in about 4 minutes.
- Telemetry on `273e000b` about every 10 s: battery = uint16 at byte 2 ÷ 512
  (95.0%, matching `bp`).
- Contact: an electrode off the skin is almost pure mains hum (50 Hz,
  100–300 µV per 1 s window); on skin the hum is 1–3 µV on the forehead and
  10–24 µV behind the ears with fair contact. The app judges contact by that
  hum plus the signal's spread (`SignalContactEstimator`).
- Running a neurosdk2 scan at the same time doesn't disturb the Muse stream,
  and neurosdk2 still finds the Mindo. Android is not verified yet.
- The app sends preset `p51`, the one the official Muse app uses on a Muse 2
  (EEG as with `p21`, plus the PPG sensor, which we don't read). `p51` is not
  yet verified on the band; `p21` was.
- During a session the EEG passes a 50 Hz and a 60 Hz notch
  (`MainsNotchFilter`), so the score and the raw recording carry no mains
  hum. The contact check uses the unfiltered signal.
