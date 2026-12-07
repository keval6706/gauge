// Declarations for the private IOHIDEventSystem API that exposes Apple Silicon
// temperature sensors. These symbols are exported by IOKit.framework but are not
// (or only partly) in the public SDK headers; no maintained library wraps them, so
// they are declared by hand (ported from the smcdump prototype's hid.c).
// The ref types are CF-bridged and Copy/Create functions are CF_RETURNS_RETAINED so
// Swift ARC owns and releases every object they return.
#ifndef CPRIVATEHID_H
#define CPRIVATEHID_H

#if !defined(__arm64__)
#error "Gauge supports Apple Silicon only"
#endif

#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>

CF_ASSUME_NONNULL_BEGIN

typedef struct CF_BRIDGED_TYPE(id) __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef struct CF_BRIDGED_TYPE(id) __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct CF_BRIDGED_TYPE(id) __IOHIDEvent *IOHIDEventRef;

extern IOHIDEventSystemClientRef _Nullable IOHIDEventSystemClientCreate(
    CFAllocatorRef _Nullable allocator) CF_RETURNS_RETAINED;
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client,
                                             CFDictionaryRef matching);
extern CFArrayRef _Nullable IOHIDEventSystemClientCopyServices(
    IOHIDEventSystemClientRef client) CF_RETURNS_RETAINED;
extern CFTypeRef _Nullable IOHIDServiceClientCopyProperty(IOHIDServiceClientRef service,
                                                          CFStringRef key) CF_RETURNS_RETAINED;
extern IOHIDEventRef _Nullable IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service,
                                                           int64_t type, int32_t options,
                                                           int64_t timestamp) CF_RETURNS_RETAINED;
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

CF_ASSUME_NONNULL_END

#endif
