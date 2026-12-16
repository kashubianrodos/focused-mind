# Focused Mind

An Android and iPhone app that reads EEG from a BrainBit-family
headband (developed against the **Mindo** band) or a **Muse 2**, estimates in real time how
focused or calm you are, and guides you with a soundscape (birds, ocean or forest).

<table align="center">
  <tr>
    <th>Focus session</th>
    <th>Meditation session</th>
  </tr>
  <tr>
    <td><img src="docs/images/focus-session.jpg" width="280"
         alt="Focus session: focus score 79, Focused, rhythm pie, focus graph and the scale gauge in Concentration"></td>
    <td><img src="docs/images/meditation-session.jpg" width="280"
         alt="Meditation session: calm score 82, Calm, rhythm pie, calm graph and the mirrored scale gauge in Relaxation"></td>
  </tr>
</table>

## Demo videos

Recorded on an iPhone:

- [Focus session with a real Mindo headband](https://www.youtube.com/shorts/2FkqSHYQ6UI)
- [Session with the built-in simulated headband](https://www.youtube.com/shorts/6iPETcF3kw8)

## Features

- **Live score** every second: the focus score (or the calm score in a
  meditation session) with its state, elapsed and remaining time, and a
  graph of the whole session.
- **Relaxation–concentration scale**: a gauge with four zones (Deep
  relaxation, Relaxation, Concentration, Deep concentration) centred on your
  own calibrated level, with an adjustable baseline.
- **Brain rhythms**: theta, alpha and beta shares as a pie and as a stacked
  chart over time.
- **Sound feedback** with birds or ocean, a trigger delay, volume and a mute
  button.
- **Sessions** of 25, 50 or 90 minutes or open-ended, with a short signal
  check and calibration first. If the headband drops out briefly, the
  session pauses and resumes.
- **Summary and history**: time per state and per zone, drops or restless
  episodes, the longest focused or calm stretch, and average rhythms.
- **CSV export** of any session, plus an optional recording of the raw EEG.
- **Background sessions**: a session keeps running with the screen locked or
  another app in front.
- **Private**: everything stays on your device.

## Session modes

Choose the mode on the start screen (**Focus | Meditation**). The app
remembers your last choice, and a label at the top of every session screen
shows which one is running.

<p align="center">
  <img src="docs/images/session-modes.jpg" width="280"
       alt="Start screen with the Focus | Meditation selector set to Meditation, session lengths, electrode contact and the Start session button">
</p>

**Focus session**: rewards concentration. The scale runs from Deep
relaxation on the left to Deep concentration on the right. The sound
follows one of two feedback modes, set in Settings:

- **Alert** (default): quiet while you are focused. The sound fades in when
  your focus drops and fades out when you are back.
- **Continuous**: the sound plays while you are focused, louder the more
  focused you are, and goes quiet when your focus drops.

**Meditation session**: rewards a calm, relaxed state. The score is turned
around: the calm score is 100 − the focus score, and the state is **Calm** or
**Restless**. The scale is mirrored, so the needle moves right as you relax.
The soundscape plays the whole time you are calm, louder the deeper you
relax, and goes silent while you are concentrating (see
[Meditation sessions](#meditation-sessions)).

## In detail

During a session the live view also shows, as in BrainBit's EEGWaves app:

- **Focus scale**, a gauge pinned to the bottom of the window, with four
  zones: Deep relaxation, Relaxation, Concentration and Deep concentration.
  The needle is the focus score. Your calibrated level sits on the
  Relaxation/Concentration boundary (the baseline, 50 by default), and the
  "deep" zones start well away from it (below 12 and above 88 at baseline
  50).
- **Brain rhythms**: a pie of the current theta, alpha and beta shares, and a
  stacked chart of them over the session.

The summary adds time per scale zone, average rhythm shares and the rhythm
chart. Sessions recorded before these existed still open without them.

### Meditation sessions

The start screen has a **Focus | Meditation** selector next to the session
length; it remembers the last type you used. A label at the top of every
session screen (and in History) says which type is running. A meditation
session uses the same headband, calibration, rhythms and history, but its
goal is the calm end of the scale:

- **Calm score**: the big number and the graph show 100 − the focus score,
  so higher is calmer. You are **Calm** in Relaxation or Deep relaxation and
  **Restless** in Concentration or Deep concentration. The boundary is your
  calibrated level (the baseline); the focus threshold isn't used.
- **Mirrored scale**: the gauge runs Deep concentration → Deep relaxation
  from left to right, so the needle moves right as you calm down.
- **Sound**: the soundscape plays the whole time you are calm, louder the
  deeper you relax (full volume in Deep relaxation). After the trigger
  delay in Concentration or above it fades out, and it comes back once you
  are calm again. The Alert/Continuous setting applies only to focus
  sessions.
- **Summary**: time calm, longest calm stretch and restless episodes take
  the place of time focused, longest focus and focus drops.

### Export

In **History**, the share button on a session (or **Export** in its detail
view) asks for a folder (on Android it saves to **Downloads › Focused
Mind** instead) and writes `focused-mind_<date>_<time>.csv`. That
file has one row per second: time, focus score, state, scale zone, theta,
alpha and beta %, gaps, feedback mode, drop/recovery marks and the session
type (`focus` or `meditation`). The focus score is the raw score in both
types; in meditation sessions the state is `calm` or `restless`. Existing
files are never overwritten (`_2`, `_3`, … is appended). On iPhone there is
no folder picker: exports go to **Files › On My iPhone › Focused Mind**.

**Settings › Data › Record raw signal** (off by default) also keeps the full
250 Hz O1/O2/T3/T4 EEG of each new session (256 Hz TP9/AF7/AF8/TP10 for a
Muse 2, with 50/60 Hz mains hum removed), about 20 MB per hour. Export
then writes a second file, `…_raw.csv`, in microvolts. Deleting a session
deletes its recording.

> The focus score is an estimate for personal, wellness use only. Focused
> Mind is not a medical device. All data stays on your device.

## Install

Each [release](https://github.com/kashubianrodos/focused-mind/releases)
has the Android app (`FocusedMind-<version>.apk`) and an unsigned iPhone
app (`FocusedMind-<version>-unsigned.ipa`); the iPhone app is also
uploaded to TestFlight. Android and iPhone builds of a release carry the
same version and build number.

### Android

Download `FocusedMind-<version>.apk` from the releases page on the
phone, open it and allow installing from that app when Android asks
(Android 11 or later). Allow **Nearby devices** on first launch. On the
first **Connect**, Android asks to pair with the band: accept it. The
screen stays on while the app is open. A session keeps running when you
switch to other apps, with a "Focus session running" notification (allow
notifications when asked).

Without a release keystore (see [CI and releases](#ci-and-releases)), each
APK is signed with a different key, so uninstall the old version before
installing a new one. Uninstalling deletes the session history; export
sessions first.

### iPhone

The app runs on iPhone (iOS 15 or later; developed for iPhone 15).
Navigation is a bottom bar, and the session keeps running with the screen
locked: the app declares Bluetooth and audio background modes, and the
feedback sounds play with the silent switch on and mix with your music.

It needs a real iPhone: BrainBit's EmotionalMath framework ships no simulator
slice, and the simulator has no Bluetooth anyway.

Tagged releases are uploaded to TestFlight by CI (see
[CI and releases](#ci-and-releases)); testers install them with Apple's
TestFlight app. To install it from source on your own iPhone:

1. In Xcode, **Settings › Accounts**, add your Apple ID.
2. `open ios/Runner.xcworkspace`, select the **Runner** target ›
   **Signing & Capabilities**, tick *Automatically manage signing* and pick
   your *Personal Team*. If the bundle ID is taken, change it to something
   unique (for example `com.<you>.focusedMind`).
3. Connect the iPhone by cable, unlock it and tap **Trust**. On the iPhone,
   turn on **Settings › Privacy & Security › Developer Mode** and restart.
4. Run `flutter run --release -d <your iPhone>` (see `flutter devices`).
5. On the iPhone, allow the developer under **Settings › General › VPN &
   Device Management**, then open Focused Mind and allow Bluetooth.

Apps signed with a free Personal Team expire after 7 days; run step 4 again
to renew. With a paid Apple Developer account pick that team in step 2;
the app then stays installed for a year.

To build without signing (for example to re-sign with another tool):
`flutter build ios --release --no-codesign` writes
`build/ios/iphoneos/Runner.app`. CI also publishes an unsigned
`FocusedMind-<version>-unsigned.ipa` (see [CI and releases](#ci-and-releases)):
install it with a tool that re-signs it with your Apple ID, such as
Sideloadly or AltStore.

## Requirements

- A Mac with macOS 12 or later (for iPhone builds and the host tests)
- For iPhone builds: the iOS platform in Xcode (**Settings › Components**,
  or `xcodebuild -downloadPlatform iOS`)
- Flutter 3.47+ (Dart 3.13+): `brew install --cask flutter`
- Xcode 27 or later (full install from the App Store; App Store Connect
  requires the iOS 27 SDK from April 2027), then
  `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` and
  `sudo xcodebuild -runFirstLaunch`
- CocoaPods: `brew install cocoapods`

Check with `flutter doctor` (the macOS/Xcode line must be green).

## Run

```sh
flutter pub get
flutter devices          # find the connected phone
flutter run -d <device>
```

Every build (including App Store, TestFlight and APK releases) offers a
**Simulated headband** in the scan list, below any real headbands and even
with Bluetooth off, so the whole app (calibration, focus score, feedback,
sessions) works without hardware. Its focus holds steady for the
first minute, long enough to calibrate, then drifts up and down over
two-minute cycles so the score and the feedback sound visibly change.

## Tests

```sh
flutter analyze
flutter test                          # unit + widget + host end-to-end tests
flutter test integration_test -d <device>  # full simulated sessions on a phone
```

Host tests load BrainBit's prebuilt `libEmStArtifacts.dylib` from the pub
cache, so the focus maths in the tests is the real vendor library.

## CI and releases

`.github/workflows/android.yml` builds `FocusedMind-<version>.apk` on every
push and pull request, and attaches it to the release on `v` tags. It also
builds `FocusedMind-<version>.aab` (a workflow artifact) to upload to Google
Play, where the app's package name is `com.kashubianrodos.focusedmind`.
Optional repository secrets sign it with your own key, so new versions
install over old ones:

| Secret | What |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Release keystore, base64-encoded (`keytool -genkeypair -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias focused-mind`, then `base64 -i release.jks`) |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Its passwords and alias |

Keep the keystore safe: an app signed with a lost key can't be updated.
On Google Play it is the upload key (Play App Signing holds the app
signing key), so a lost one can be reset through Play Console support.

`.github/workflows/ios.yml` builds the iPhone app without code signing on
every push and pull request, packages it as
`FocusedMind-<version>-unsigned.ipa` (a run artifact), and attaches it to
the release on `v` tags. Both iOS jobs run on GitHub's `xcode-27` image
(a preview) with Xcode 27.2 selected explicitly, so every build uses the
iOS 27 SDK.

Its `testflight` job signs the app and uploads it to TestFlight on `v`
tags and when started by hand (**Actions › iOS › Run workflow**), with
the version and build number described in
[Releases and versions](#releases-and-versions). One-time setup:

1. In [App Store Connect](https://appstoreconnect.apple.com), **Apps › +
   › New App**, iOS, bundle ID `com.kashubianrodos.focusedMind` (register
   it under **Certificates, Identifiers & Profiles › Identifiers** first if
   it is not listed).
2. **Users and Access › Integrations › App Store Connect API › Team Keys**,
   generate a key with the **Admin** role (needed for Apple to create the
   distribution certificate) and download the `.p8` file. Note its key ID
   and the issuer ID.
3. In Keychain Access, export your *Apple Development* certificate with
   its private key as a `.p12` with a password.
4. Add the repository secrets:

| Secret | What |
|---|---|
| `APPLE_TEAM_ID` | Your team ID (Membership details on developer.apple.com) |
| `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` | The API key's ID and the issuer ID |
| `APP_STORE_CONNECT_KEY_P8` | The `.p8` file's contents (`gh secret set APP_STORE_CONNECT_KEY_P8 < AuthKey_XXXX.p8`) |
| `IOS_SIGNING_P12_BASE64` | The `.p12`, base64-encoded (`base64 -i dev.p12 \| gh secret set IOS_SIGNING_P12_BASE64`) |
| `IOS_SIGNING_P12_PASSWORD` | Its password |

After processing (a few minutes), the build appears under **TestFlight**
in App Store Connect; add yourself as an internal tester to install it.

`.github/workflows/test.yml` runs `flutter analyze` and `flutter test` on
every push to `main` and every pull request, on a macOS runner because the
host tests load BrainBit's macOS library.

### Releases and versions

The version lives in `pubspec.yaml` (`version: 0.3.0+1`); the part after
`+` is only used for local builds. `tool/ci_version.sh` gives the Android
and iOS workflows the same version and build number:

- **Version:** from the tag on tag builds, otherwise from `pubspec.yaml`.
  The tag must match `pubspec.yaml`, or the build fails.
- **App version:** the version without a pre-release suffix
  (`0.3.0-beta.1` ships as `0.3.0`), because iOS accepts numbers only.
- **Build number:** the number of commits, the same on both platforms and
  rising with every commit, so new Android builds install over old ones and
  each TestFlight upload is unique.

To release, set the new version in `pubspec.yaml`, commit, then tag and
push:

```sh
git tag v0.3.0 && git push origin v0.3.0
```

The tag builds the APK and the unsigned IPA, publishes both in a GitHub
release with generated notes, and uploads the signed build to TestFlight.
Tags with a `-`, such as `v0.3.0-beta.1`, are marked as pre-releases.

## Headband

- Switch the band on and keep it close to the phone, then use **Scan** on the
  Focus page. The last band you connected is offered as one-click connect.
- Before each session the app checks electrode contact (BrainBit: O1/O2 at
  the back, T3/T4 at the temples; Muse 2: AF7/AF8 on the forehead, TP9/TP10
  behind the ears). Move hair aside under any electrode shown as poor.
- Calibration takes about 10 seconds: sit still with your eyes open. The
  focus score is relative to that calibrated level, which scores the
  **Baseline** (50 by default). If feedback marks you as distracted too
  often, raise the baseline in Settings; lower it for stricter feedback.
- Mindo is reported by the BrainBit SDK as **BrainBit Black** and must be
  paired (bonded) before it connects. Android pairs it on the first
  connect. See [docs/hardware.md](docs/hardware.md).
- **Muse 2:** hold the button until the lights move from side to side, and
  make sure the Muse app is not connected to the band. It connects over its
  own Bluetooth protocol (no Interaxon SDK). The Muse can't measure
  electrode resistance, so contact quality comes from the signal: mostly
  how much mains hum (50/60 Hz) an electrode picks up. Muse S and the 2016
  Muse are untested.

## Project layout

| Path | What |
|---|---|
| `lib/headband/` | Device models, `HeadbandConnection` (timeouts, reconnection), simulator, `NeuroSdkHeadbandSource` and the FFI binding to the neurosdk2 C API |
| `lib/headband/muse/` | Muse 2: Bluetooth protocol, sample assembly, signal-based contact quality, `MuseHeadbandSource` |
| `native/`, `hook/build.dart` | C++ shim that copies SDK callback data for Dart, compiled automatically by the build hook |
| `lib/focus/` | `EmotionalMath` estimator, `FocusEngine` (calibration, 1 Hz smoothed score and rhythm shares), baseline-centred `ScoreScale` and scale zones, focus states |
| `lib/feedback/` | Drop/recovery tracking, gain policy for both modes, audio playback |
| `lib/sessions/` | Session lifecycle, recording, local JSON storage, raw EEG recording, CSV export |
| `lib/ui/`, `lib/app/` | Screens and app wiring |
| `archive/macos/` | Discontinued macOS app (runner project and menu bar), kept for reference |
| `android/` | Android app: Bluetooth permissions, pairing before connect, Downloads folder for export (`MainActivity.kt`) |
| `third_party/neurosdk2/` | Vendored C headers for the FFI binding (`dart run ffigen --config ffigen.yaml`) |
| `assets/sounds/` | Soundscapes (generated by `python3 tool/generate_sounds.py`, plus a Pixabay forest recording), see `LICENSES.md` |
| `openspec/` | Specs, design and task list for this change |

## Third-party licenses

| Component | Use | License |
|---|---|---|
| [`neurosdk2`](https://pub.dev/packages/neurosdk2) 1.0.21 (BrainBit SDK) | Headband connection and signal; prebuilt `libneurosdk2`, C headers vendored in `third_party/neurosdk2/` | MIT, © 2025 BrainBit LLC ([`third_party/neurosdk2/LICENSE`](third_party/neurosdk2/LICENSE)) |
| [`em_st_artifacts`](https://pub.dev/packages/em_st_artifacts) 1.0.4 (BrainBit) | Emotional-state maths (`libEmStArtifacts`) | MIT, © 2024 BrainBit Inc |
| [`flutter_reactive_ble`](https://pub.dev/packages/flutter_reactive_ble) 5.6.0 | Bluetooth LE for the Muse 2 | BSD-3-Clause, © 2019 Signify Holding |
| Muse 2 protocol | UUIDs, commands and packet layout, as documented by [muse-js](https://github.com/urish/muse-js) (no code copied) | muse-js is MIT. Muse is a trademark of Interaxon Inc. |
| Forest soundscape | `assets/sounds/forest.m4a` | Pixabay Content License, see [`assets/sounds/LICENSES.md`](assets/sounds/LICENSES.md) |

Flutter bundles each pub package's `LICENSE` into the app's license registry.
