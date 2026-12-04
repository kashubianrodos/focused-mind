# Proposal

## Why

The app works only with BrainBit-family headbands (Mindo, BrainBit,
BrainBit 2). The Interaxon Muse 2 is one of the most common consumer EEG
headbands, so many people who want neurofeedback already own one. The
developer owns a Muse 2 too, so support can be tested on real hardware.

## What Changes

- The scan also finds Muse 2 headbands, listed by name with real BrainBit
  bands, above the simulated headband. Connecting, reconnecting, battery
  level, the low-battery warning, sessions, scores, feedback and history work
  as they do with a BrainBit band.
- A new Muse 2 Bluetooth source talks to the band directly over Bluetooth LE.
  It uses the protocol documented by open-source projects (muse-js, MIT) and
  adds a BSD-licensed BLE package, `flutter_reactive_ble`. It doesn't use
  Interaxon's SDK. `flutter_blue_plus` was rejected because its licence
  requires a paid licence for for-profit use.
- The focus estimate (BrainBit's EmotionalMath, bipolar mode) uses the Muse
  2's four EEG electrodes as left = TP9−AF7 and right = TP10−AF8, at the
  band's 256 Hz.
- Contact quality before a session comes from the EEG signal itself for Muse
  2, because the band can't measure electrode resistance. It still shows good,
  fair or poor per electrode and still gates calibration.
- Electrode names follow the connected band everywhere they are shown: contact
  view, raw-signal CSV header (TP9, AF7, AF8, TP10 for Muse 2) and stored raw
  recordings. Existing sessions keep the BrainBit names.
- Not included: the Muse S, Muse (2016) and Muse 2's PPG, accelerometer and
  gyroscope. Other Muse models may work but are not tested or claimed.
- Timing: the work happens on a branch. It doesn't affect the 0.4.3 build in
  App Store review. It ships in a release after 0.4.4, the Xcode 27 build.

## Capabilities

### New Capabilities

None. Muse 2 support extends the existing headband connection behavior.

### Modified Capabilities

- `headband-connection`: discovery and the supported-headbands list include
  the Muse 2. Contact quality can be derived from the signal when the band
  can't measure resistance.
- `session-export`: the raw-signal recording and its CSV use the electrode
  names of the band that recorded the session, not always O1, O2, T3, T4.

## Impact

- New: `lib/headband/muse_headband_source.dart` (BLE, Muse protocol, packet
  decoding, signal-based contact quality) and a BLE adapter interface, so it
  can be tested without hardware.
- Changed: `lib/headband/models.dart` (new `HeadbandFamily.muse2`, electrode
  labels per family), `lib/app/services.dart` (register the source),
  `lib/ui/contact_view.dart`, `lib/sessions/` (store the family with a
  session, CSV header, timestamp precision at 256 Hz).
- Dependency: `flutter_reactive_ble` (BSD-3). It uses the Bluetooth
  permissions already declared (iOS usage text; Android `BLUETOOTH_SCAN` with
  `neverForLocation`, `BLUETOOTH_CONNECT`).
- Store texts: the App Store and Google Play descriptions, the App Review
  notes and the README name the Muse 2 as supported. "Muse" is Interaxon's
  trademark, so it's used only to say the app works with the band.
- Order: archive `answer-app-review-information-request` before this change,
  because both change the "Discover nearby headbands" requirement.
