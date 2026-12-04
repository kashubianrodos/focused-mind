# Design

## Context

See proposal.md for the motivation. The relevant parts of the app today:

- **Headband sources.** Every device sits behind `HeadbandSource`
  (`scan`, `connect`, `setMode(idle | resistance | signal)`, `linkChanges`,
  `battery`, `resistance`, `signal`, `samplingRate`).
  - `MultiHeadbandSource` merges the sources by family and forwards to the
    source that owns the connected device.
  - `HeadbandConnection` owns timeouts, reconnection (60 s) and state.
  - `AppServices.create` registers `NeuroSdkHeadbandSource` (BrainBit
    families) and `SimulatedHeadbandSource`.
- **Samples.** `EegSample(o1, o2, t3, t4)` is in volts. `Electrode` is
  `{o1, o2, t3, t4}`, and `ContactReport` maps electrodes to quality.
  `contact_view.dart` labels them "O1 (back left)" and so on.
- **Estimator.** `EmotionalMathEstimator` takes its sampling rate from
  `connection.samplingRate` and pushes bipolar channels left = t3 − o1,
  right = t4 − o2. It has its own artifact detection and is calibrated
  relative to each session.
- **Raw recording.** Records hold a timestamp plus four values, timestamped at
  `connection.samplingRate`. The CSV header is fixed to
  `o1_uv, o2_uv, t3_uv, t4_uv`, and timestamps have 4 decimals. That is enough
  at 250 Hz, but at 256 Hz (step 0.00390625 s) neighbouring rows can round to
  the same value.
- **Sessions.** `SessionRecord` doesn't store which band was used.
- **Muse 2 protocol.** This is the public protocol documented by muse-js
  (MIT). It was confirmed on the user's band in task 2.1 (2026-12-04,
  Muse-9260 on an iPhone 15 with iOS 27.2.1):
  - The band advertised `0xFE8D` and connected in under 1 s.
  - All characteristics are notify-only, except control, which takes
    write-without-response.
  - `h`, `p21`, `s` and `d` each got `{"rc":0}`. `s` also returns `hn`
    (name), `sn` (serial, for example `4104-K8UJ-9260`) and `bp` (battery
    %).
  - Each EEG channel delivered 21–22 packets/s with no sequence gaps over
    about 4 minutes.
  - Telemetry battery (95.0%) matched `bp`.
  - Decoded EEG on skin was 5–20 µV std. The captures are in
    `test/headband/fixtures/muse2_*.txt`.
  - Coexistence (task 2.2, iOS) was tested by running a neurosdk2 scan while
    the Muse streamed.
    - The Muse kept 20–22 packets/s per channel with no gaps and no
      disconnects.
    - neurosdk2 found the Mindo (as "BrainBit Black") right after it was
      switched on.
    - Android hasn't been tested yet.
  - The band advertises a name starting with `Muse` and GATT service
    `0xFE8D`.
  - Control characteristic `273e0001-4c4d-454d-96be-f03bac821358`. A command
    is written as one length byte, then ASCII text, then `\n`: `h` halt,
    `p21` preset (EEG without AUX), `s` status, `d` start streaming,
    `v1` version.
  - EEG characteristics `273e0003` (TP9), `273e0004` (AF7), `273e0005` (AF8)
    and `273e0006` (TP10), all ending `-4c4d-454d-96be-f03bac821358`. Each
    notification carries a 16-bit sequence number and 12 samples packed as
    12-bit unsigned values. A sample is µV = 0.48828125 × (raw − 2048).
    That gives 256 Hz, so about 21 packets per second per channel.
  - Telemetry characteristic `273e000b`. It carries a sequence number, then
    battery as uint16 / 512 = percent, then fuel gauge, ADC voltage and
    temperature.

## Goals / Non-Goals

**Goals:**
- Muse 2 support is one more `HeadbandSource`. Connection policy, the session
  pipeline and the UI flow stay shared.
- The protocol code can be tested without hardware: packet decoding, command
  encoding and contact quality are pure Dart, and BLE is behind a small
  adapter interface.
- Existing BrainBit behavior and stored data stay as they are.

**Non-Goals:**
- PPG, accelerometer and gyroscope, and the AUX channel.
- Muse S or Muse (2016) specific handling, such as different presets.
- Switching BrainBit bands to the new BLE package.
- Tuning the focus model per band beyond what task 6 shows is needed.

## Decisions

1. **Direct BLE with `flutter_reactive_ble`.**
   - Rejected: Interaxon's own SDK. Access and its terms are not a fit for a
     small free app, and it would add a second native vendor SDK.
   - Rejected: `flutter_blue_plus`. Its licence (v1.6) requires a paid
     licence for for-profit use.
   - `flutter_reactive_ble` is BSD-3 and maintained (5.6.0, September 2026).
   - `universal_ble` is the fallback if `flutter_reactive_ble` misbehaves
     next to neurosdk2.
   - The package sits behind `MuseBle`, a small interface: `statusStream`,
     `scan(serviceUuid)`, `connect(id)` (a connection-state stream),
     `write(char, bytes)` and `subscribe(char)`. Tests fake it.

2. **`MuseHeadbandSource implements HeadbandSource`**, registered in
   `AppServices.create` for `{HeadbandFamily.muse2}`. It sits before the
   simulator, so the scan order stays real bands first.
   - **Scan:** filter on service `0xFE8D` and a name starting `Muse`. List
     the advertised name. The serial number is the name's suffix, and the
     address is the BLE device id.
   - **Bluetooth state:** map the BLE status (`poweredOff`, `unauthorized`,
     `unsupported`) to `BluetoothUnavailableException`, so the connect
     panel's guidance works unchanged.
   - **Connect:** connect, then `h`, `p21`, subscribe to telemetry and the
     four EEG characteristics, then `d`. Complete once the first telemetry or
     EEG packet arrives.
   - **Link:** connection-state changes feed `linkChanges`.
     `HeadbandConnection` already retries by calling `connect` again, so
     reconnection needs no new policy.
   - **`setMode`:** Muse streams EEG in both `resistance` and `signal`, and
     the mode only decides where data goes:
     - `resistance`: into the contact estimator, which emits a
       `ContactReport` once a second.
     - `signal`: into `signal` as `EegSample` batches.
     - `idle`: send `h`.
   - **`samplingRate`:** 256.

3. **Assembling samples.** A `MusePacketDecoder` unpacks the 12 samples per
   channel. A `MuseSampleAssembler` aligns the four channels by sequence
   number and emits `EegSample`s once all four channels for a sequence have
   arrived. A sequence gap (a lost packet) fills the missing samples with the
   channel's last value and is counted. The estimator's artifact detection
   handles the step, and keeping the sample count right keeps the raw
   timestamps correct. A gap longer than 1 s drops the partial data instead.

4. **Electrode mapping: keep the four slots, label them per band.**
   - `EegSample` keeps its four fields, now documented as slots. Muse maps
     AF7 → `o1`, AF8 → `o2`, TP9 → `t3` and TP10 → `t4`.
   - With this mapping the estimator's bipolar pairs become left = TP9 − AF7
     and right = TP10 − AF8: a temporal electrode against a non-temporal one
     on the same side, as with BrainBit. The estimator doesn't change.
   - Labels move to `HeadbandFamily`, via `electrodeNames` and
     `electrodeLabel(Electrode)`. Muse gives "AF7 (left forehead)", "AF8
     (right forehead)", "TP9 (left ear)" and "TP10 (right ear)". BrainBit
     keeps today's labels. `ContactView` and the CSV read the labels from the
     family.
   - Rejected: renaming `EegSample` and `Electrode` to role names. That would
     churn every test and the estimator for no behavior gain.

5. **Contact quality from the signal (Muse).** Over a sliding 1 s window per
   channel:
   - Remove the mean and compute the standard deviation and the share of
     samples within 2% of either rail. Rail is raw 0 or 4095, so about
     ±1000 µV after centring.
   - **Poor:** more than 10% railed, std > 100 µV (lifted or moving), or
     std < 1 µV (flat, no contact).
   - **Good:** std ≤ 30 µV.
   - **Fair:** anything else.
   - The thresholds are starting values from the muse-js and Mind Monitor
     community, and task 6 tunes them on the user's band.
   - **Finding from task 2.1:** an electrode off the skin is dominated by
     mains hum. In 1 s windows, its 50 Hz amplitude was 100–300 µV, and 50 Hz
     made up 97–100% of its power. On skin, the amplitude was 1–3 µV
     (forehead) or 10–24 µV (ears with fair contact). Std alone misjudges the
     ears: fair ear contact still shows 15–70 µV std, with spikes.
   - So contact quality also measures the 50/60 Hz amplitude in each window,
     taking the larger of the two so it works in both mains regions:
     - Good: under 5 µV.
     - Fair: under 40 µV.
     - Poor: 40 µV or more, plus the flat and rail checks.
   - The std rule is then only a movement check: std > 200 µV means poor.
   - Task 3.3 tests this against the three fixtures (partial contact,
     forehead only, worn).
   - Quality is reported once a second, so the existing 1 s update rule and
     the calibration gate (`allAtLeastFair`) apply unchanged.
   - The logic sits in a pure `SignalContactEstimator`, so it can be tested
     with synthetic signals.

6. **Sessions record their band.** `SessionRecord` gets an optional
   `headbandFamily`, stored as its enum name.
   - Missing means a session from before this change, which is treated as
     BrainBit.
   - The raw CSV header becomes `t_s` plus `<name>_uv` for each slot in the
     family's names. For Muse that is `t_s,af7_uv,af8_uv,tp9_uv,tp10_uv`, in
     slot order o1, o2, t3, t4, so the file format doesn't change.
   - Timestamps get 6 decimals, so 1/256 s steps never collide.
   - The binary raw format is unchanged.

7. **The simulator stays BrainBit-shaped.** Simulator sessions record as
   `simulated` with BrainBit labels. Nothing changes there.

8. **Coexistence with neurosdk2.** Both sources scan at the same time, as
   they do now with the simulator. On Android, starting more than 5 scans in
   30 s gets the app throttled. `MuseHeadbandSource` starts exactly one scan
   per user scan and stops it on `stopScan` or when the scan times out.

## Risks / Trade-offs

- [EmotionalMath was tuned for T3/T4 against O1/O2. With frontal AF7/AF8 the
  bipolar channels carry more eye-blink and frontal-muscle signal, so scores
  may be noisier or artifacts flagged more often.] → Task 6 checks it with
  the user's band: calibration has to finish, the score has to react to
  eyes-closed relaxation and mental arithmetic, and artifacts must stay under
  about 20% while sitting still. If they don't, adjust the artifact
  thresholds per family, or add a 1 Hz high-pass before pushing. Record the
  outcome in this file.
- [The protocol is reverse-engineered, and a Muse firmware update could
  change it.] → All UUIDs and commands live in one constants file, and the
  decoder is unit-tested against captured packets from the real band.
- [Running two BLE stacks (neurosdk2 and flutter_reactive_ble) in one app
  could conflict on CoreBluetooth or Android.] → Task 2 is a spike on both
  platforms before the full build. If they conflict, switch to
  `universal_ble`, or scan with one stack at a time.
- [Signal-based contact quality is less direct than resistance.] → The
  thresholds are tuned on real data, and the spec only requires
  good/fair/poor and the calibration gate.
- [Trademark.] → Say "works with Muse 2", with no Muse logo, and keep the
  Interaxon trademark notice in the store texts.
- [Packet loss at 21 packets/s/channel over a weak link.] → Gap fill plus a
  counter, logged in debug builds. Reconnection is unchanged.

## Migration Plan

- **Data:** no migration. Old sessions have no `headbandFamily` and keep
  BrainBit labels.
- **Rollback:** revert the branch. Sessions recorded with a Muse 2 keep their
  data, but an older app would export them under BrainBit names.
- **Order:** archive `answer-app-review-information-request` first, because
  both change "Discover nearby headbands". Release after 0.4.4.

## Open Questions

- Does the user's Muse 2 firmware need `p20` (with AUX) or `p21`? Task 2
  confirms it. Either works with this design.
