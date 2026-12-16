# Sound module design

A new Gauge module, **Sound**, for the output and input devices, their volume, and per-app
volume and output. Written for Gauge from Apple's Core Audio documentation; no code is taken
from other projects (vorssaint-utils, the inspiration for the feature list, is GPL-3.0 and
Gauge is MIT).

## Scope

| Feature | What the user gets | macOS |
|---|---|---|
| Output switcher | Pick the output device in the dropdown or with a shortcut that cycles outputs. Optionally lower the volume when headphones disconnect. | 14.0 |
| Output volume | Volume slider and mute for the current output; a Volume menu bar item. | 14.0 |
| Microphone tools | Pick the input device and set its level; Mic Mute with a shortcut and a menu bar indicator. | 14.0 |
| Per-app volume mixer | A slider per app playing audio, 0–200% (boost with a limiter so it doesn't clip); pin and reorder apps. | 14.2 |
| Per-app output | Send one app to another output, for example music on speakers while a call uses a headset. | 14.2 |

On macOS 14.0 and 14.1 the mixer and per-app output are hidden; the rest works.

## Architecture

Follows [ADDING_A_FEATURE.md](../ADDING_A_FEATURE.md): a `SoundFeature` module with
`SoundMonitor`, a model, views and preferences, and system calls in `SystemKit`.

### SystemKit: `AudioHardware`

A thin, tested wrapper over the Core Audio HAL (`AudioObjectGetPropertyData` and friends),
public API only:

- Devices: list with name, UID, transport type (built-in, USB, Bluetooth, AirPlay…), whether
  it has output and input streams; default output, input and system output, get and set.
- Volume and mute per device and scope: `kAudioDevicePropertyVolumeScalar` on the main
  element, falling back to the per-channel elements when the device has no main control;
  `kAudioDevicePropertyMute`; whether each is settable.
- Headphones: the built-in output's data source (`kAudioDevicePropertyDataSource`, `hdpn`) and
  transport type, to tell when headphones are unplugged or a Bluetooth headset disconnects.
- Listeners (`AudioObjectAddPropertyListenerBlock`) for the device list, the defaults, volume,
  mute and data source, delivered on the main queue, so the model is event-driven rather
  than polled.

### Per-app audio (macOS 14.2+): `ProcessTapRouter`

Uses Core Audio process taps, Apple's public API for capturing an app's audio:

1. List processes playing audio: `kAudioHardwarePropertyProcessObjectList`, with each
   process object's PID, bundle ID and `kAudioProcessPropertyIsRunningOutput`.
2. For an app whose volume isn't 100% or whose output isn't the default, create a tap with
   `CATapDescription(stereoMixdownOfProcesses:)` and `muteBehavior = .mutedWhenTapped`, so
   the app is silenced at the source and Gauge plays it instead.
3. Create a private aggregate device holding the tap and the chosen output device, and run
   an IOProc on it that copies the tapped audio to the output with the app's gain applied.
   Above 100% a soft limiter keeps peaks under full scale. Gain changes ramp over ~20 ms so
   moving a slider doesn't click.
4. Tear the tap and aggregate down when the app returns to 100% on the default output, quits,
   or its output device disappears (falling back to the default output).

Real-time rules for the IOProc: no allocation, locks, Swift async or Objective-C messaging;
gain and limiter state are read from atomics.

Permission: macOS asks for **System Audio Recording** the first time a tap is created.
`Info.plist` gets `NSAudioCaptureUsageDescription`. Until it is granted the mixer shows its
sliders disabled with a button to request access, and nothing else is affected.

### Model, items and dropdown

- `SoundModel` (`@MainActor @Observable`): devices, defaults, volumes, mutes, app list, per-app
  settings, permission state. Updated by the HAL listeners; per-app settings persisted by
  bundle ID in `UserDefaults` (`sound.app.<bundleID>.volume`, `.output`, `.pinned`).
- Menu bar items (off by default):
  - **Volume** (`sound.volume`): output volume as value, bar or ring; a speaker symbol that
    shows mute; red is never used.
  - **Microphone** (`sound.mic`): a mic or crossed-out mic, for Mic Mute; symbol only.
- Dropdown tiles (Edit Dropdown sections): **Output** (device list, volume slider, mute),
  **Apps** (the mixer: per-app slider, percent, output menu, pin), **Input** (device list,
  level slider, Mic Mute), then the Apps row.
- Shortcuts (via `HotkeyKit`, set on the Sound page): **Next Output**, **Mic Mute**.
- Options on the Sound page: lower the volume to a chosen level when headphones disconnect
  (off by default); allow boost past 100% (on).

### Mic Mute

Turning it on sets every input device's mute where it has one, and its input volume to 0
where it hasn't, remembering the previous values to restore. The indicator shows the state;
the dropdown warns when a device has neither control, so it can't be muted by Gauge.

## Testing

- Pure, tested logic: gain and limiter maths, volume fallback across channels, choosing the
  next output, headphone-disconnect detection, per-app settings persistence, which apps need
  a tap.
- `AudioHardware` behind a protocol, so the model is tested with a fake HAL.
- The real HAL and taps are checked by hand: switching outputs, volume keys staying in sync,
  boost, routing an app to another device, unplugging headphones, Mic Mute in a call.

## Stages

Each stage is its own PR and release.

1. **Output** – `AudioHardware`, the Sound module, Volume item, Output tile, Next Output
   shortcut, headphone-disconnect option.
2. **Microphone** – Input tile, Mic Mute, its shortcut and the Microphone item.
3. **Mixer** – process taps, per-app volume with boost and limiter, the permission flow.
4. **Per-app output** – an output menu per app in the mixer, routing through the same taps.

Stages 3 and 4 carry the most risk (real-time audio, permission, device changes) and need
the most hands-on checking.
