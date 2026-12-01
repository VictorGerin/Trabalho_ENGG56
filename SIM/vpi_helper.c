#include <vpi_user.h>
#include <stddef.h>
#include "vpi_rng.h"

/*
 * VPI Helper: funções utilitárias para as testbenches.
 *
 * Números pseudoaleatórios reproduzíveis (xorshift32), com fluxos independentes:
 *   $rnd_seed(stream, seed)        define a semente do fluxo (0..RNG_STREAMS-1)
 *   $rnd_u32(stream)               função: próximo número de 32 bits
 *   $rnd_range(stream, lo, hi)     função: inteiro uniforme em [lo, hi]
 *
 * O mesmo gerador (vpi_rng.h) é usado pelo Generator em C, então uma semente
 * reproduz exatamente a mesma simulação.
 */

static rng_t streams[RNG_STREAMS];

static int arg_int(vpiHandle it) {
    s_vpi_value v; v.format = vpiIntVal;
    vpi_get_value(vpi_scan(it), &v);
    return v.value.integer;
}

static rng_t *stream_of(int id) {
    if (id < 0 || id >= RNG_STREAMS) id = 0;
    return &streams[id];
}

static void ret_int(vpiHandle systf, int x) {
    s_vpi_value v; v.format = vpiIntVal; v.value.integer = x;
    vpi_put_value(systf, &v, NULL, vpiNoDelay);
}

static PLI_INT32 rnd_seed_calltf(PLI_BYTE8 *u) {
    (void)u;
    vpiHandle it = vpi_iterate(vpiArgument, vpi_handle(vpiSysTfCall, NULL));
    int id   = arg_int(it);
    int seed = arg_int(it);
    vpi_free_object(it);
    rng_seed(stream_of(id), (unsigned)seed);
    return 0;
}

static PLI_INT32 rnd_u32_calltf(PLI_BYTE8 *u) {
    (void)u;
    vpiHandle sys = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it  = vpi_iterate(vpiArgument, sys);
    int id = arg_int(it);
    vpi_free_object(it);
    ret_int(sys, (int)rng_next(stream_of(id)));
    return 0;
}

static PLI_INT32 rnd_range_calltf(PLI_BYTE8 *u) {
    (void)u;
    vpiHandle sys = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it  = vpi_iterate(vpiArgument, sys);
    int id = arg_int(it);
    int lo = arg_int(it);
    int hi = arg_int(it);
    vpi_free_object(it);
    ret_int(sys, rng_range(stream_of(id), lo, hi));
    return 0;
}

static PLI_INT32 int_sizetf(PLI_BYTE8 *u) { (void)u; return 32; }

static void register_helper(void) {
    s_vpi_systf_data t;

    t.type = vpiSysTask; t.sysfunctype = 0;
    t.tfname = "$rnd_seed"; t.calltf = rnd_seed_calltf;
    t.compiletf = NULL; t.sizetf = NULL; t.user_data = NULL;
    vpi_register_systf(&t);

    t.type = vpiSysFunc; t.sysfunctype = vpiIntFunc; t.sizetf = int_sizetf;
    t.tfname = "$rnd_u32";   t.calltf = rnd_u32_calltf;   vpi_register_systf(&t);
    t.tfname = "$rnd_range"; t.calltf = rnd_range_calltf; vpi_register_systf(&t);

    for (int i = 0; i < RNG_STREAMS; i++) rng_seed(&streams[i], 0);
}

void (*vlog_startup_routines[])(void) = { register_helper, 0 };
