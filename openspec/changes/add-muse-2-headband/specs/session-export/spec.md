# Spec Delta

## MODIFIED Requirements

### Requirement: Optional raw EEG recording
The app SHALL offer a "Record raw signal" setting, off by default, that states its storage cost. While the setting is on, the app SHALL save the raw signal of each of the connected band's four EEG electrodes for each new session (O1, O2, T3 and T4 for BrainBit-family bands; TP9, AF7, AF8 and TP10 for Muse 2), with a timestamp per sample, on the device alongside the session, together with which electrodes they are. Deleting the session SHALL delete its raw recording.

#### Scenario: Recording on
- **WHEN** the setting is on and the user completes a session
- **THEN** the session's raw signal is kept on the device, and the session is marked in history as having a raw recording

#### Scenario: Recording off
- **WHEN** the setting is off
- **THEN** no raw signal is stored for new sessions

#### Scenario: Delete removes the recording
- **WHEN** the user deletes a session that has a raw recording
- **THEN** the raw recording is deleted from the device too

### Requirement: Export the raw signal
When a session has a raw recording, Export SHALL also write it as a second CSV into the same folder, with a header row and one row per sample: seconds since session start, then the four electrodes of the band that recorded it in microvolts, named in the header (O1, O2, T3, T4 for BrainBit-family bands; TP9, AF7, AF8, TP10 for Muse 2). Timestamps SHALL be precise enough that consecutive samples never share a value. Sessions recorded before this change SHALL export with the BrainBit names.

#### Scenario: Export with raw signal
- **WHEN** the user exports a session that has a raw recording
- **THEN** two CSV files are written to the chosen folder: the timeline and the raw signal

#### Scenario: Export of a Muse 2 recording
- **WHEN** the user exports a session recorded with a Muse 2 and "Record raw signal" on
- **THEN** the raw-signal CSV header names TP9, AF7, AF8 and TP10, and its timestamps step by 1/256 s with no two rows sharing a value
