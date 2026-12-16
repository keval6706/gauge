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
