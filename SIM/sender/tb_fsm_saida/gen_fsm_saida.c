#include <vpi_user.h>
#include <stddef.h>
#include "../../common/vpi_rng.h"

/*
 * Generator em C (via VPI) para a tb_fsm_saida_moore.
 *
 * Descritor (10 campos):
 *   0: id            (1..N, -1 = fim)
 *   1: n_words       (palavras a enviar, 1..16)
 *   2: ack_rise_min  (atraso minimo para ACK subir apos REQ=1)
 *   3: ack_rise_max  (atraso maximo para ACK subir)
 *   4: ack_fall_min  (atraso minimo para ACK cair apos REQ=0)
 *   5: ack_fall_max  (atraso maximo para ACK cair)
 *   6: spurious_ack  (ciclos de ACK falso em RD_IDLE com count=0)
 *   7: rlen          (duracao do reset em ciclos; 0 = pulso curto de 1 ns)
 *   8: rst_mid       (0=nenhum, 1=reset com REQ alto, 2=reset em WAIT_ACK_LOW)
 *   9: seed          (semente da transacao para o Driver)
 */

typedef struct {
    const char *name;
    int f[9];
} case_t;

static const case_t DIRECTED[] = {
    /*                              nw rmn rmx fmn fmx spur rlen rmid seed */
    {"Nominal 16 palavras",        {16,  0,  0,  0,  0,   0,   2,   0, 0x201}},
    {"ACK rapido (1-2 ciclos)",    {16,  1,  2,  1,  2,   0,   2,   0, 0x202}},
    {"ACK lento subida (5-12)",    {16,  5, 12,  0,  1,   0,   2,   0, 0x203}},
    {"ACK lento descida (5-12)",   {16,  0,  1,  5, 12,   0,   2,   0, 0x204}},
    {"Apenas 1 palavra",           { 1,  1,  2,  1,  2,   0,   2,   0, 0x205}},
    {"ACK falso em RD_IDLE",       { 8,  1,  2,  1,  2,   5,   2,   0, 0x206}},
    {"Reset com REQ alto",         {16,  4,  6,  1,  2,   0,   2,   1, 0x207}},
    {"Reset em WAIT_ACK_LOW",      {16,  1,  2,  4,  6,   0,   2,   2, 0x208}},
    {"Reset curto (1 ns)",         {16,  0,  2,  0,  2,   0,   0,   0, 0x209}},
    {"Reset longo (15 ciclos)",    {16,  0,  2,  0,  2,   0,  15,   0, 0x20A}},
    {"Reset curto com REQ alto",   {16,  4,  6,  1,  2,   0,   0,   1, 0x20B}},
    {"Consecutiva 1",              {16,  0,  3,  0,  3,   0,   2,   0, 0x20C}},
    {"Consecutiva 2",              {16,  0,  3,  0,  3,   0,   2,   0, 0x20D}},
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

    vpi_printf("Generator FSM Saida (C/VPI): %d dirigidos + %d aleatorios (seed %u)\n",
               N_DIRECTED, g_n_rand, (unsigned)seed);
    return 0;
}

static PLI_INT32 gen_next_calltf(PLI_BYTE8 *ud) {
    (void)ud;
    vpiHandle h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it = vpi_iterate(vpiArgument, h);

    if (g_idx >= N_DIRECTED + g_n_rand) {
        put_int(it, -1);
        for (int i = 0; i < 9; i++) put_int(it, 0);
        vpi_free_object(it);
        return 0;
    }

    int id = g_idx + 1;
    int f[9];

    if (g_idx < N_DIRECTED) {
        for (int i = 0; i < 9; i++) f[i] = DIRECTED[g_idx].f[i];
        vpi_printf("  [%3d] %s\n", id, DIRECTED[g_idx].name);
    } else {
        int n_words = rng_range(&g_rng, 1, 16);
        int rmax    = rng_range(&g_rng, 0, 8);
        int rmin    = rng_range(&g_rng, 0, rmax);
        int fmax    = rng_range(&g_rng, 0, 8);
        int fmin    = rng_range(&g_rng, 0, fmax);
        int spur    = (rng_range(&g_rng, 0, 9) < 2) ? rng_range(&g_rng, 1, 5) : 0;
        int rlen    = (rng_range(&g_rng, 0, 9) == 0) ? 0 : rng_range(&g_rng, 1, 8);
        int rmid    = (rng_range(&g_rng, 0, 9) < 3) ? rng_range(&g_rng, 1, 2) : 0;
        if (rmid == 1 && rmin < 2) { rmin = 2; if (rmax < rmin) rmax = rmin + 2; }
        if (rmid == 2 && fmin < 2) { fmin = 2; if (fmax < fmin) fmax = fmin + 2; }
        int seed    = (int)(rng_next(&g_rng) & 0x7FFFFFFF);
        if (seed == 0) seed = 1;

        f[0] = n_words; f[1] = rmin; f[2] = rmax; f[3] = fmin; f[4] = fmax;
        f[5] = spur;    f[6] = rlen; f[7] = rmid; f[8] = seed;
    }

    g_idx++;
    put_int(it, id);
    for (int i = 0; i < 9; i++) put_int(it, f[i]);
    vpi_free_object(it);
    return 0;
}

static void register_gen_vpi(void) {
    s_vpi_systf_data tf_init = {
        .type = vpiSysTask, .tfname = "$gen_fsm_saida_init",
        .calltf = gen_init_calltf, .compiletf = NULL, .sizetf = NULL, .user_data = NULL
    };
    s_vpi_systf_data tf_next = {
        .type = vpiSysTask, .tfname = "$gen_fsm_saida_next",
        .calltf = gen_next_calltf, .compiletf = NULL, .sizetf = NULL, .user_data = NULL
    };
    vpi_register_systf(&tf_init);
    vpi_register_systf(&tf_next);
}

void (*vlog_startup_routines[])(void) = { register_gen_vpi, 0 };
