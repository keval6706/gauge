# Private and undocumented APIs

Gauge reads hardware sensors, and Apple provides no public API for some of them. This file lists every private or undocumented interface the project uses. A pull request that adds another one must add an entry here (the PR checklist asks for it).

Rules for any such API:

- Isolate it in `SystemKit` (and `CPrivateHID` for C declarations). No other module may import `IOKit` or `CPrivateHID`.
- It must fail gracefully: return an empty result or throw a typed error, never crash.
- Prefer a public API whenever one exists.

## IOHIDEventSystemClient (private)

**What.** The `IOHIDEventSystemClient*`, `IOHIDServiceClient*` and `IOHIDEvent*` functions in `IOKit.framework`. They are exported by the framework but missing from the public SDK headers.

**Why.** On Apple Silicon, die and board temperatures are exposed as HID temperature services (usage page `0xff00`, usage `5`). No public API or maintained library provides them.

**Where.**

- `Packages/GaugeKit/Sources/CPrivateHID/include/CPrivateHID.h` holds the hand-written declarations. The CF types are annotated (`CF_BRIDGED_TYPE`, `CF_RETURNS_RETAINED`) so Swift ARC releases everything the functions return.
- `Packages/GaugeKit/Sources/SystemKit/HID/HIDSensors.swift` (`HIDSensors.temperatures()`) is the only caller.

**If Apple removes or changes it.** If the symbols disappear the app would fail to link, so the declarations would have to be removed or loaded dynamically. If the API merely stops returning data, `HIDSensors.temperatures()` returns an empty array (no client, no services, or no events) and temperature sensors are hidden. Nothing crashes. Features that depend on temperatures must treat an empty list as "no sensors".

## AppleSMC user client (undocumented)

**What.** The System Management Controller, reached by opening the `AppleSMC` IOKit service and calling its struct method with key-info and read-key commands. The interface is undocumented but has been stable for many years and is widely used by monitoring tools.

**Why.** Fan speeds and many temperatures are only available through SMC keys.

**Where.** `Packages/GaugeKit/Sources/SystemKit/SMC/` (`SMCConnection`, `SMCParam`, `SMCKey`, `SMCValue`, `SMCValueDecoder`). It uses the public IOKit calls `IOServiceOpen` and `IOConnectCallStructMethod` with an undocumented struct layout.

**Read-only.** Gauge only reads keys (key count, key at index, key info, read). It never writes SMC keys.

**If it changes.** Opening the connection or reading a key throws a `SystemKitError`; callers keep their last good value and report `.unavailable`.

## Probing

`swift run --package-path Packages/GaugeKit sensor-probe` lists SMC keys with their type and value, and `--hid` lists the HID temperature sensors.
