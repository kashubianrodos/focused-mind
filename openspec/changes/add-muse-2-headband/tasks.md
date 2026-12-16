# Tasks

## 1. Setup

- [x] 1.1 Add `flutter_reactive_ble` (latest 5.x, BSD-3) to `pubspec.yaml`, run `flutter pub get` and `cd ios && pod install`, and commit the lock files. Verify that `flutter analyze` is clean, `flutter build ios --no-codesign` and `flutter build apk --debug` succeed, and the licence shown by `flutter pub deps` / the package page is BSD.
  > Done 2026-12-04: 5.6.0 (BSD). iOS builds locally via Swift Package Manager (Podfile.lock unchanged). Android CI run 47360773068 passes after raising `compileSdk` to 37, which reactive_ble_mobile 5.6 requires, with `android.suppressUnsupportedCompileSdk=37` because AGP 9.1 recommends 36 at most.

## 2. Protocol spike on the real band (go/no-go)

- [x] 2.1 Add a debug-only screen or `main_muse_probe.dart` that scans for service `0xFE8D`, connects to the user's Muse 2, sends `h`, `p21`, `d`, subscribes to `273e0003`–`273e0006` and `273e000b`, and logs packet rates and the first decoded values. The user runs it on their iPhone and on Android. Verify that all four EEG characteristics notify at about 21 packets/s, battery decodes to a plausible percent, and decoded µV are within ±1000 while worn. Save about 10 s of raw notifications as hex to `test/headband/fixtures/muse2_packets.txt`.
  > Done on iOS 2026-12-04 (Muse-9260, iPhone 15, iOS 27.2.1): 21–22 packets/s per channel, no gaps, battery 95% matching `bp`, on-skin EEG 5–20 µV std. Three captures saved as `test/headband/fixtures/muse2_partial_contact.txt`, `muse2_forehead_contact.txt` and `muse2_worn.txt`. Android skipped by the user's decision; it is checked with the full app in 6.1.
- [x] 2.2 In the same probe, scan with neurosdk2 at the same time, with a Mindo band on if available. Verify that both bands are found and the Muse keeps streaming while neurosdk2 scans, on iOS and Android. If they conflict, stop and record the result in design.md, then try `universal_ble` before going on.
  > Done on iOS 2026-12-04: during a neurosdk2 scan the Muse kept full rate with no gaps, and the Mindo ("BrainBit Black") was found as soon as it was switched on. Android is checked in 6.1.
- [x] 2.3 Record the confirmed UUIDs, the preset (`p21` or `p20`) and the scaling in design.md, replacing "must be confirmed", then delete the probe. Verify that design.md has no unconfirmed protocol values and no probe code remains.
  > Done: confirmed values are in design.md Context (preset `p21` works, no AUX needed); the open question is removed and `lib/main_muse_probe.dart` is deleted.

## 3. Protocol and signal code (pure Dart)

- [x] 3.1 Add `lib/headband/muse/muse_protocol.dart`: the UUID constants, command encoding (length byte, ASCII, `\n`), `MusePacketDecoder` (sequence number plus 12 × 12-bit samples in µV) and a telemetry decoder (battery %). Verify with `test/headband/muse/muse_protocol_test.dart`: known byte vectors from the fixture decode to the expected values, and `encode('d')` equals `[2, 0x64, 0x0a]`.
- [x] 3.2 Add `MuseSampleAssembler`, which aligns the 4 channels by sequence, maps AF7/AF8/TP9/TP10 to `o1`/`o2`/`t3`/`t4`, converts to volts, gap-fills short losses and drops gaps over 1 s. Verify with unit tests covering in-order, interleaved, one lost packet (sample count preserved) and a long gap.
- [x] 3.3 Add `SignalContactEstimator` (1 s window: std, railed share, and the thresholds from design D5) that emits a `ContactReport` once a second. Verify with unit tests on synthetic signals: 10 µV noise is good, 60 µV is fair, flat is poor, railed is poor, and one lifted channel is poor while the others stay good. Then replay the fixture and check that it reports all four electrodes as good or fair.

## 4. Muse source

- [x] 4.1 Add the `MuseBle` interface plus a `ReactiveMuseBle` adapter on `flutter_reactive_ble`, mapping BLE status to `BluetoothUnavailableException`. Verify with a unit test using a fake status stream for powered off, unauthorized and unsupported.
- [x] 4.2 Add `MuseHeadbandSource implements HeadbandSource` (design D2): scan filter and `DeviceInfo` (family `muse2`), connect sequence, `linkChanges`, `battery`, `setMode` routing, `samplingRate` = 256, one scan per user scan. Verify with `test/headband/muse_headband_source_test.dart` against a fake `MuseBle`: devices listed, connect writes `h, p21, d` in order and completes on the first packet, resistance mode emits contact reports, signal mode emits `EegSample` batches, a dropped link emits `false`, and reconnect resumes streaming.
- [x] 4.3 Add `HeadbandFamily.muse2`, `electrodeNames` and `electrodeLabel` per family (design D4). Register the source in `AppServices.create` before the simulator. Verify that `models_test.dart` covers the labels and the `DeviceInfo` JSON round-trip for `muse2`, that `multi_headband_source_test.dart` lists a fake Muse device above the simulator, and that `flutter test` passes.

## 5. UI and sessions

- [x] 5.1 `ContactView` takes the connected family and shows its labels; the poor-contact hint names the right electrodes. Verify with a widget test: a Muse report shows "AF7 (left forehead)" and so on, and a BrainBit report is unchanged.
- [x] 5.2 Store `headbandFamily` in `SessionSummary` (optional; missing means BrainBit) and set it when a session starts. Verify with `session_models_test.dart`: JSON with and without the field round-trips, and old JSON loads.
- [x] 5.3 Raw CSV: header from the session's family (`t_s,af7_uv,af8_uv,tp9_uv,tp10_uv` for Muse) and timestamps with 6 decimals. Verify with `session_csv_test.dart`: a 256 Hz recording has a Muse header and no duplicate `t_s`, and a legacy session keeps `o1_uv,o2_uv,t3_uv,t4_uv`.
- [x] 5.4 Connect panel and README: say supported bands are BrainBit family and Muse 2, and add a Muse tip ("hold the button until the lights move left to right to enter pairing mode; Muse must not be connected to the Muse app"). Verify with a `connect_screen_test.dart` check for the text, and by reading the README diff.

- [x] 5.5 Preset `p51` and a 50/60 Hz mains notch on the Muse signal (design D9, added at the user's request). Verify with `notch_filter_test.dart` (hum removed, 2–30 Hz kept, no DC transient, state kept across batches) and `muse_headband_source_test.dart` (connect writes `h, p51, d`; signal mode removes hum; resistance mode still judges hum as poor).

## 6. Real-band validation

- [ ] 6.1 Confirm that `p51` answers `{"rc":0}` and the EEG still arrives at about 21 packets/s per channel (else go back to `p21`, design D9). Release a TestFlight build from the branch (manual `ios.yml` dispatch) and an APK. On Android, also check that a BrainBit band is found while the Muse streams (the Android half of 2.1 and 2.2). The user runs 2 focus sessions and 1 meditation session of 5 minutes or more with the Muse 2 and "Record raw signal" on. Verify that calibration finishes in under 60 s, the score moves up during mental arithmetic and down with eyes closed, the artifact share while sitting still is below about 20%, background audio keeps playing, and a reconnect after switching the band off and on for 10 s works. Record the results in design.md.
  > Partly done 2026-12-16 on a debug build (iPhone 15): `p51` confirmed (`{"rc":0}`, 21.2–21.4 packets/s per channel), calibration fast, score moved the right way. Only short sessions so far, accepted by the user's decision. Full-length sessions, artifact share, background audio, the reconnect and the Android check are still to do on the TestFlight build and the APK. See design.md "Validation on the real band".
- [ ] 6.2 If 6.1 shows noisy or over-flagged scores, tune them per family: artifact thresholds and/or a 1 Hz high-pass for Muse, plus the contact thresholds. Replay the exported raw CSVs through the estimator in a test, add that test, and verify the tuned values pass it. If 6.1 passed, mark this N/A in a note.
- [ ] 6.3 Export one Muse session and check the raw CSV opens with the TP9/AF7/AF8/TP10 header. Verify that the file is in Files › Focused Mind (iOS) or Downloads (Android).

## 7. Store texts and release

- [ ] 7.1 Update `store/app-store/` (description, review notes "Supported headbands", keeping the notes under 4,000 characters), `store/google-play/listing.md` and `docs/` support page to name Muse 2 as supported, with "Muse is a trademark of Interaxon Inc." Verify by reading the diff and checking the notes length with a script.
- [ ] 7.2 Open a PR, wait for checks, and merge once the user approves. Verify that `main` contains the change and `flutter test` passes in CI.

## Workflow follow-up

- ~~Archive `answer-app-review-information-request` before archiving this change.~~ Done on 2026-12-16.
- Release in the version after 0.4.4, then archive with `/opsx:archive`.
