#include <vpi_user.h>
#include <stddef.h>
#include "../../common/vpi_rng.h"

/*
 * Generator em C (via VPI) para a tb_fsm_entrada_moore.
 *
 * Descritor (9 campos):
 *   0: id           (1..N, -1 = fim)
 *   1: n_words      (palavras a tentar enviar; >16 testa bloqueio em WR_DONE)
 *   2: gap_min      (ciclos ociosos minimos entre palavras)
 *   3: gap_max      (ciclos ociosos maximos entre palavras)
 *   4: valid_at_rst (1 = mantem VALID alto durante o reset)
 *   5: rst_len      (duracao do reset em ciclos; 0 = pulso curto de 1 ns)
 *   6: rst_mid      (0 = sem reset no meio; >0 = reset apos K palavras aceitas)
 *   7: post_cycles  (ciclos extras apos o bloco para observar WR_DONE)
 *   8: seed         (semente da transacao para o Driver)
 */

typedef struct {
    const char *name;
    int f[8];
} case_t;

static const case_t DIRECTED[] = {
    /*                           nw  gmn gmx vrst rlen rmid post seed */
    {"Nominal 16 palavras",     {16,  0,  0,   0,   2,   0,  10, 0x101}},
    {"Gaps pequenos (1-3)",     {16,  1,  3,   0,   2,   0,   8, 0x102}},
    {"Gaps grandes (5-15)",     {16,  5, 15,   0,   2,   0,   8, 0x103}},
    {"17 palavras (17a bloq.)", {17,  0,  0,   0,   2,   0,  10, 0x104}},
    {"20 palavras rajada",      {20,  0,  0,   0,   2,   0,  10, 0x105}},
    {"VALID alto no reset",     {16,  0,  1,   1,   3,   0,   8, 0x106}},
    {"Reset apos 1 palavra",    {16,  0,  2,   0,   2,   1,   4, 0x107}},
    {"Reset apos 8 palavras",   {16,  0,  2,   0,   2,   8,   4, 0x108}},
    {"Reset apos 15 palavras",  {16,  0,  2,   0,   2,  15,   4, 0x109}},
    {"Reset apos 16 (WR_DONE)", {16,  0,  1,   0,   2,   0,  12, 0x10A}},
    {"Reset curto (1 ns)",      {16,  0,  2,   0,   0,   0,   8, 0x10B}},
    {"Reset longo (20 ciclos)", {16,  0,  2,   0,  20,   0,   8, 0x10C}},
    {"Reset curto no meio (5)", {16,  0,  1,   0,   0,   5,   4, 0x10D}},
    {"Consecutiva 1",           {16,  0,  3,   0,   2,   0,   6, 0x10E}},
    {"Consecutiva 2",           {16,  0,  3,   0,   2,   0,   6, 0x10F}},
};

#define N_DIRECTED ((int)(sizeof(DIRECTED) / sizeof(DIRECTED[0])))

static rng_t g_rng;
static int g_idx = 0;
static int g_n_rand = 100;

static int get_int(vpiHandle it) {
    vpiHandle h = vpi_scan(it);
    s_vpi_value v;
    v.format = vpiIntVal;
    vpi_get_value(h, &v);
    return v.value.integer;
}

static void put_int(vpiHandle it, int val) {
    vpiHandle h = vpi_scan(it);
    s_vpi_value v;
    v.format = vpiIntVal;
    v.value.integer = val;
    vpi_put_value(h, &v, NULL, vpiNoDelay);
}

static PLI_INT32 gen_init_calltf(PLI_BYTE8 *ud) {
    (void)ud;
    vpiHandle h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it = vpi_iterate(vpiArgument, h);
    int n_rand = get_int(it);
    int seed   = get_int(it);
    vpi_free_object(it);

    g_n_rand = (n_rand < 0) ? 0 : n_rand;
    g_idx = 0;
    rng_seed(&g_rng, (unsigned)seed);

    vpi_printf("Generator FSM Entrada (C/VPI): %d dirigidos + %d aleatorios (seed %u)\n",
               N_DIRECTED, g_n_rand, (unsigned)seed);
    return 0;
}

static PLI_INT32 gen_next_calltf(PLI_BYTE8 *ud) {
    (void)ud;
    vpiHandle h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it = vpi_iterate(vpiArgument, h);

    if (g_idx >= N_DIRECTED + g_n_rand) {
        put_int(it, -1);
        for (int i = 0; i < 8; i++) put_int(it, 0);
        vpi_free_object(it);
        return 0;
    }

    int id = g_idx + 1;
    int f[8];

    if (g_idx < N_DIRECTED) {
        for (int i = 0; i < 8; i++) f[i] = DIRECTED[g_idx].f[i];
        vpi_printf("  [%3d] %s\n", id, DIRECTED[g_idx].name);
    } else {
        int n_words = (rng_range(&g_rng, 0, 9) < 3)
                        ? rng_range(&g_rng, 17, 22)
                        : 16;
        int gmax    = rng_range(&g_rng, 0, 8);
        int gmin    = rng_range(&g_rng, 0, gmax);
        int vrst    = (rng_range(&g_rng, 0, 9) < 2) ? 1 : 0;
        int rlen    = (rng_range(&g_rng, 0, 9) == 0) ? 0 : rng_range(&g_rng, 1, 10);
        int rmid    = (rng_range(&g_rng, 0, 9) < 3) ? rng_range(&g_rng, 1, 15) : 0;
        int post    = rng_range(&g_rng, 2, 12);
        int seed    = (int)(rng_next(&g_rng) & 0x7FFFFFFF);
        if (seed == 0) seed = 1;

        f[0] = n_words; f[1] = gmin; f[2] = gmax; f[3] = vrst;
        f[4] = rlen;    f[5] = rmid; f[6] = post; f[7] = seed;
    }

    g_idx++;
    put_int(it, id);
    for (int i = 0; i < 8; i++) put_int(it, f[i]);
    vpi_free_object(it);
    return 0;
}

static void register_gen_vpi(void) {
    s_vpi_systf_data tf_init = {
        .type = vpiSysTask, .tfname = "$gen_fsm_entrada_init",
        .calltf = gen_init_calltf, .compiletf = NULL, .sizetf = NULL, .user_data = NULL
    };
    s_vpi_systf_data tf_next = {
        .type = vpiSysTask, .tfname = "$gen_fsm_entrada_next",
        .calltf = gen_next_calltf, .compiletf = NULL, .sizetf = NULL, .user_data = NULL
    };
    vpi_register_systf(&tf_init);
    vpi_register_systf(&tf_next);
}

void (*vlog_startup_routines[])(void) = { register_gen_vpi, 0 };
