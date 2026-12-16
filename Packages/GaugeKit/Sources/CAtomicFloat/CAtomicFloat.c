#include "CAtomicFloat.h"
#include <stdatomic.h>
#include <stdlib.h>

struct GaugeAtomicFloat {
    _Atomic(float) value;
};

GaugeAtomicFloat *gauge_atomic_float_create(float value) {
    GaugeAtomicFloat *atomic = malloc(sizeof(GaugeAtomicFloat));
    if (atomic != NULL) {
        atomic_init(&atomic->value, value);
    }
    return atomic;
}

void gauge_atomic_float_destroy(GaugeAtomicFloat *atomic) { free(atomic); }

float gauge_atomic_float_load(const GaugeAtomicFloat *atomic) {
    return atomic_load_explicit((_Atomic(float) *)&atomic->value, memory_order_relaxed);
}

void gauge_atomic_float_store(GaugeAtomicFloat *atomic, float value) {
    atomic_store_explicit(&atomic->value, value, memory_order_relaxed);
}

struct GaugeAtomicCounter {
    _Atomic(unsigned long long) value;
};

GaugeAtomicCounter *gauge_atomic_counter_create(void) {
    GaugeAtomicCounter *counter = malloc(sizeof(GaugeAtomicCounter));
    if (counter != NULL) {
        atomic_init(&counter->value, 0);
    }
    return counter;
}

void gauge_atomic_counter_destroy(GaugeAtomicCounter *counter) { free(counter); }

unsigned long long gauge_atomic_counter_load(const GaugeAtomicCounter *counter) {
    return atomic_load_explicit((_Atomic(unsigned long long) *)&counter->value, memory_order_relaxed);
}

void gauge_atomic_counter_add(GaugeAtomicCounter *counter, unsigned long long amount) {
    atomic_fetch_add_explicit(&counter->value, amount, memory_order_relaxed);
}
