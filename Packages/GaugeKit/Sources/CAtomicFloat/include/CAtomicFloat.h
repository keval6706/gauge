#ifndef C_ATOMIC_FLOAT_H
#define C_ATOMIC_FLOAT_H

/// A float that one thread writes and another reads without a lock, for audio settings read on
/// Core Audio's real-time thread. Opaque: create, read, write and destroy it with these.
typedef struct GaugeAtomicFloat GaugeAtomicFloat;

/// A new atomic float holding `value`. Destroy it with gauge_atomic_float_destroy.
GaugeAtomicFloat *gauge_atomic_float_create(float value);
/// Frees `atomic`.
void gauge_atomic_float_destroy(GaugeAtomicFloat *atomic);
/// The current value.
float gauge_atomic_float_load(const GaugeAtomicFloat *atomic);
/// Replaces the value.
void gauge_atomic_float_store(GaugeAtomicFloat *atomic, float value);

/// A counter that the real-time thread adds to and another thread reads without a lock.
typedef struct GaugeAtomicCounter GaugeAtomicCounter;

/// A new counter at 0. Destroy it with gauge_atomic_counter_destroy.
GaugeAtomicCounter *gauge_atomic_counter_create(void);
/// Frees `counter`.
void gauge_atomic_counter_destroy(GaugeAtomicCounter *counter);
/// The current count.
unsigned long long gauge_atomic_counter_load(const GaugeAtomicCounter *counter);
/// Adds `amount`.
void gauge_atomic_counter_add(GaugeAtomicCounter *counter, unsigned long long amount);

#endif
