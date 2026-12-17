// Gauge reads Apple Silicon temperature sensors through private IOHIDEventSystem calls
// exported by IOKit.framework but missing from the SDK headers (ported from the smcdump
// prototype's hid.c). See docs/PRIVATE_APIS.md.
//
// The calls are not declared here: SystemKit's HIDSensors looks them up at run time with
// dlsym, so if a macOS release removes or renames one, temperatures go missing instead of
// the app failing to launch. This module only pins the architecture.
#ifndef CPRIVATEHID_H
#define CPRIVATEHID_H

#if !defined(__arm64__)
#error "Gauge supports Apple Silicon only"
#endif

#endif
