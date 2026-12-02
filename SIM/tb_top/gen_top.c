#include <vpi_user.h>
#include <stdio.h>
#include <stdint.h>
#include "../common/vpi_rng.h"

/*
 * Descritor de transacao para tb_top (14 campos):
 *  0: id           (1..N; -1 = fim)
 *  1: half_a       (meio-periodo CLK_A em ns)
 *  2: half_b       (meio-periodo CLK_B em ns)
 *  3: phase_b      (defasagem inicial CLK_B em ns)
 *  4: n_words      (16 nominal; >16 testa 17a palavra bloqueada)
 *  5: data_mode    (0=seq, 1=rand, 2=0x0000, 3=0xFFFF, 4=AAAA/5555, 5=walk1, 6=walk0)
 *  6: seed
 *  7: in_gap_min   (ciclos com IN_VALID=0 entre palavras)
 *  8: in_gap_max
 *  9: out_gap_min  (ciclos com OUT_READY=0 entre palavras)
 * 10: out_gap_max
 * 11: rst_point    (0=nenhum, 1=apos k entradas, 2=apos k saidas)
 * 12: rst_arg      (k)
 * 13: rst_len      (ciclos de CLK_A em reset; 0 = pulso curto 1 ns)
 */

typedef struct {
    const char *name;
    int f[14];
} txn_t;

static const txn_t DIRECTED[] = {
    {"Clocks iguais em fase (10ns/10ns)",     { 1,  5,  5, 0, 16, 0, 401, 0, 0, 0,  0, 0,  0,  3}},
    {"Clocks iguais defasados (10ns/10ns)",   { 2,  5,  5, 3, 16, 1, 402, 0, 0, 0,  0, 0,  0,  3}},
    {"CLK_A > CLK_B (10ns vs 16ns)",          { 3,  5,  8, 1, 16, 1, 403, 0, 1, 0,  1, 0,  0,  3}},
    {"CLK_B > CLK_A (16ns vs 10ns)",          { 4,  8,  5, 2, 16, 1, 404, 0, 1, 0,  1, 0,  0,  3}},
    {"CLK_A >> CLK_B (6ns vs 40ns)",          { 5,  3, 20, 0, 16, 1, 405, 0, 0, 0,  0, 0,  0,  3}},
    {"CLK_B >> CLK_A (40ns vs 6ns)",          { 6, 20,  3, 1, 16, 1, 406, 0, 0, 0,  0, 0,  0,  3}},
    {"IN_VALID lento (gaps 4-8)",             { 7,  5,  7, 2, 16, 1, 407, 4, 8, 0,  0, 0,  0,  3}},
    {"OUT_READY com backpressure (3-8)",      { 8,  7,  5, 1, 16, 1, 408, 0, 0, 3,  8, 0,  0,  3}},
    {"17a palavra bloqueada",                 { 9,  5,  6, 0, 18, 1, 409, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao 0x0000",                         {10,  5,  7, 0, 16, 2, 410, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao 0xFFFF",                         {11,  5,  7, 0, 16, 3, 411, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao 0xAAAA/0x5555",                  {12,  6,  5, 2, 16, 4, 412, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao walking-1",                      {13,  5,  9, 1, 16, 5, 413, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao walking-0",                      {14,  9,  5, 1, 16, 6, 414, 0, 1, 0,  1, 0,  0,  3}},
    {"Reset durante entrada (6 palavras)",    {15,  5,  8, 1, 16, 1, 415, 0, 2, 0,  1, 1,  6,  3}},
    {"Reset durante saida (5 palavras)",      {16,  5,  8, 1, 16, 1, 416, 0, 1, 1,  3, 2,  5,  3}},
    {"Reset curto assincrono (1 ns)",         {17,  5,  7, 2, 16, 1, 417, 0, 1, 0,  1, 0,  0,  0}},
    {"Reset longo (15 ciclos)",               {18,  5,  7, 2, 16, 1, 418, 0, 1, 0,  1, 0,  0, 15}},
};

#define N_DIR ((int)(sizeof(DIRECTED) / sizeof(DIRECTED[0])))

static int g_idx = 0, g_nrand = 50;
static rng_t g_rng[4];

static int get_int(vpiHandle it) {
    vpiHandle h = vpi_scan(it);
    s_vpi_value v = { .format = vpiIntVal };
    vpi_get_value(h, &v);
    return v.value.integer;
}

static void put_int(vpiHandle it, int val) {
    vpiHandle h = vpi_scan(it);
    s_vpi_value v = { .format = vpiIntVal };
    v.value.integer = val;
    vpi_put_value(h, &v, NULL, vpiNoDelay);
}

static PLI_INT32 gen_init(PLI_BYTE8 *u) {
    (void)u;
    vpiHandle call = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it = vpi_iterate(vpiArgument, call);
    g_nrand = get_int(it);
    uint32_t seed = (uint32_t)get_int(it);
    vpi_free_object(it);
    if (seed == 0) seed = 0xC0FFEE04u;
    for (int i = 0; i < 4; i++) rng_seed(&g_rng[i], seed ^ (0x9E3779B9u * (uint32_t)(i + 1)));
    g_idx = 0;
    vpi_printf("Generator TOP CDC (C/VPI): %d dirigidos + %d aleatorios (seed %u)\n",
               N_DIR, g_nrand, seed);
    for (int i = 0; i < N_DIR; i++)
        vpi_printf("  [%3d] %s\n", DIRECTED[i].f[0], DIRECTED[i].name);
    vpi_printf("Total: %d transacoes\n\n", N_DIR + g_nrand);
    return 0;
}

static PLI_INT32 gen_next(PLI_BYTE8 *u) {
    (void)u;
    vpiHandle call = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle it = vpi_iterate(vpiArgument, call);
    int f[14];
    if (g_idx < N_DIR) {
        for (int i = 0; i < 14; i++) f[i] = DIRECTED[g_idx].f[i];
        g_idx++;
    } else if (g_idx < N_DIR + g_nrand) {
        int id = g_idx + 1;
        g_idx++;
        f[0]  = id;
        f[1]  = rng_range(&g_rng[0], 3, 15);
        f[2]  = rng_range(&g_rng[0], 3, 15);
        f[3]  = rng_range(&g_rng[0], 0, f[2] - 1);
        f[4]  = (rng_range(&g_rng[1], 0, 99) < 15) ? rng_range(&g_rng[1], 17, 19) : 16;
        f[5]  = rng_range(&g_rng[1], 0, 6);
        f[6]  = (int)(rng_next(&g_rng[1]) & 0x7FFFFFFFu);
        f[7]  = rng_range(&g_rng[2], 0, 2);
        f[8]  = f[7] + rng_range(&g_rng[2], 0, 4);
        f[9]  = rng_range(&g_rng[2], 0, 2);
        f[10] = f[9] + rng_range(&g_rng[2], 0, 4);
        int rp = rng_range(&g_rng[3], 0, 99);
        if (rp < 25) {
            f[11] = (rp < 13) ? 1 : 2;
            f[12] = rng_range(&g_rng[3], 1, 14);
        } else {
            f[11] = 0; f[12] = 0;
        }
        int rl = rng_range(&g_rng[3], 0, 99);
        f[13] = (rl < 15) ? 0 : (rl < 30 ? rng_range(&g_rng[3], 6, 12) : rng_range(&g_rng[3], 2, 4));
    } else {
        f[0] = -1;
        for (int i = 1; i < 14; i++) f[i] = 0;
    }
    for (int i = 0; i < 14; i++) put_int(it, f[i]);
    vpi_free_object(it);
    return 0;
}

static void reg_gen(void) {
    s_vpi_systf_data t1 = { vpiSysTask, 0, "$gen_top_init", gen_init, NULL, NULL, NULL };
    s_vpi_systf_data t2 = { vpiSysTask, 0, "$gen_top_next", gen_next, NULL, NULL, NULL };
    vpi_register_systf(&t1);
    vpi_register_systf(&t2);
}

void (*vlog_startup_routines[])(void) = { reg_gen, 0 };
