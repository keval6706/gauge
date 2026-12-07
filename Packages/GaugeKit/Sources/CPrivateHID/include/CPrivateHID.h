// Declarations for the private IOHIDEventSystem functions Gauge needs to read Apple
// Silicon temperature sensors. They are exported by IOKit.framework but missing from
// the SDK headers; no maintained library wraps them, so they are declared by hand
// (ported from the smcdump prototype's hid.c). See docs/PRIVATE_APIS.md.
//
// The client and service types, IOHIDEventSystemClientCopyServices and
// IOHIDServiceClientCopyProperty are public SDK API and come from the IOKit headers
// included below. The public IOHIDEventSystemClientCreateSimpleClient is not used: on
// macOS 27.2.1 its services list the sensors but return no temperature events.
//
// IOHIDEventRef is CF-bridged and Create/Copy functions are CF_RETURNS_RETAINED, so
// Swift ARC owns and releases every object they return.
#ifndef CPRIVATEHID_H
#define CPRIVATEHID_H

#if !defined(__arm64__)
#error "Gauge supports Apple Silicon only"
#endif

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include <IOKit/hidsystem/IOHIDServiceClient.h>
#include <stdint.h>

CF_ASSUME_NONNULL_BEGIN

typedef struct CF_BRIDGED_TYPE(id) __IOHIDEvent *IOHIDEventRef;

/// Private: a full event system client, whose services deliver events.
extern IOHIDEventSystemClientRef _Nullable IOHIDEventSystemClientCreate(
    CFAllocatorRef _Nullable allocator) CF_RETURNS_RETAINED;
/// Private: limits the client's services to those matching `matching`.
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client,
                                             CFDictionaryRef matching);
/// Private: the service's current event of `type` (15 = temperature), or NULL.
extern IOHIDEventRef _Nullable IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service,
                                                           int64_t type, int32_t options,
                                                           int64_t timestamp) CF_RETURNS_RETAINED;
/// Private: a floating-point field of `event` (temperature field = 15 << 16).
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

CF_ASSUME_NONNULL_END

#endif
