# Spec Delta

## MODIFIED Requirements

### Requirement: Discover nearby headbands
The app SHALL scan over Bluetooth LE for supported headbands (BrainBit family and Muse 2) and list each found device with its name and serial number while the scan runs. Real headbands SHALL be listed before the simulated headband.

#### Scenario: Headband found during scan
- **WHEN** the user starts a scan and a powered-on supported headband is in range
- **THEN** the device appears in the list with its name and serial number within 10 seconds, above the simulated headband

#### Scenario: Muse 2 found during scan
- **WHEN** the user starts a scan and a powered-on Muse 2 in pairing mode is in range
- **THEN** the Muse 2 appears in the list with the name it advertises (for example "Muse-1A2B") within 10 seconds, above the simulated headband

#### Scenario: No headband found
- **WHEN** a scan runs for 15 seconds without finding a supported real device
- **THEN** the app stops scanning and tells the user no headband was found, with a hint to power the band on and retry, and points to the simulated headband to try the app without one

### Requirement: Supported headbands
The app SHALL support the Mindo band (reported by the BrainBit SDK as a "Headband" device), BrainBit, BrainBit 2 and the Interaxon Muse 2, and every supported band SHALL provide the same connection, contact-quality, battery and focus features.

#### Scenario: Mindo band
- **WHEN** the user scans with a powered-on Mindo band in range
- **THEN** the Mindo band is listed, connects, and provides EEG data, contact quality and battery level like any other supported band

#### Scenario: Muse 2
- **WHEN** the user selects a found Muse 2
- **THEN** it connects, shows contact quality for TP9, AF7, AF8 and TP10 and its battery level, and a session runs through signal check, calibration, live score, audio feedback and summary as with a BrainBit band

#### Scenario: Muse 2 reconnects after a drop
- **WHEN** an established Muse 2 connection drops and the band is reachable again within 60 seconds
- **THEN** the app shows reconnecting during the gap and returns to connected, with EEG resuming, without user action

### Requirement: Electrode contact quality
Outside a running session the app SHALL show contact quality for each electrode of the connected band, under that band's electrode names, as good, fair or poor, updated at least once per second while connected. For a band that measures electrode resistance, quality SHALL come from the resistance; for a band that cannot (Muse 2), it SHALL come from the EEG signal of that electrode.

#### Scenario: Poor contact on one electrode
- **WHEN** one electrode has poor skin contact
- **THEN** that electrode is shown as poor and the app suggests adjusting the band

#### Scenario: Muse 2 electrode off the skin
- **WHEN** a Muse 2 is connected and one electrode, for example AF7, is lifted off the skin
- **THEN** within 2 seconds AF7 is shown as poor while the electrodes still on the skin are shown as good or fair

#### Scenario: Muse 2 worn correctly
- **WHEN** a Muse 2 is worn with all four electrodes on clean skin and the wearer sits still
- **THEN** all four electrodes are shown as good or fair within 5 seconds, so calibration can start
