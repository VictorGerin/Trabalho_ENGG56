#include <vpi_user.h>
#include <stdio.h>
#include <stdint.h>
#include "../../common/vpi_rng.h"

/*
 * Descritor de transacao para tb_receiver (13 campos):
 *  0: id           (1..N; -1 = fim)
 *  1: n_words      (quantos REQs enviar; >16 testa 17o REQ bloqueado apos rx_done)
 *  2: data_mode    (0=seq, 1=rand, 2=0x0000, 3=0xFFFF, 4=AAAA/5555, 5=walk1, 6=walk0)
 *  3: seed
 *  4: req_hi_min   (ciclos extras mantendo in_req=1 apos in_ack=1)
 *  5: req_hi_max
 *  6: req_lo_min   (ciclos com in_req=0 entre palavras)
 *  7: req_lo_max
 *  8: rdy_gap_min  (ciclos com out_ready=0 entre palavras na saida)
 *  9: rdy_gap_max
 * 10: rst_point    (0=nenhum, 1=apos k palavras recebidas, 2=apos k palavras na saida)
 * 11: rst_arg      (k)
 * 12: rst_len      (ciclos de reset; 0 = pulso curto 1 ns)
 */

typedef struct {
    const char *name;
    int f[13];
} txn_t;

static const txn_t DIRECTED[] = {
    {"Nominal 16 palavras",            { 1, 16, 0, 301, 0, 0, 0, 0, 0,  0, 0,  0,  3}},
    {"REQ lento, saida rapida",        { 2, 16, 1, 302, 2, 5, 3, 8, 0,  0, 0,  0,  3}},
    {"REQ rapido, backpressure saida", { 3, 16, 1, 303, 0, 0, 0, 0, 2,  6, 0,  0,  3}},
    {"Backpressure pesado (5-15)",     { 4, 16, 1, 304, 0, 1, 0, 1, 5, 15, 0,  0,  3}},
    {"Padrao 0x0000",                  { 5, 16, 2, 305, 0, 1, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao 0xFFFF",                  { 6, 16, 3, 306, 0, 1, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao 0xAAAA/0x5555",           { 7, 16, 4, 307, 0, 1, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao walking-1",               { 8, 16, 5, 308, 0, 1, 0, 1, 0,  1, 0,  0,  3}},
    {"Padrao walking-0",               { 9, 16, 6, 309, 0, 1, 0, 1, 0,  1, 0,  0,  3}},
    {"17o REQ bloqueado apos rx_done", {10, 17, 1, 310, 0, 1, 0, 1, 0,  0, 0,  0,  3}},
    {"Reset durante recepcao (5)",     {11, 16, 1, 311, 0, 1, 0, 1, 0,  0, 1,  5,  3}},
    {"Reset durante recepcao (12)",    {12, 16, 1, 312, 0, 1, 0, 1, 0,  0, 1, 12,  3}},
    {"Reset durante saida (4)",        {13, 16, 1, 313, 0, 1, 0, 1, 1,  3, 2,  4,  3}},
    {"Reset curto (1 ns)",             {14, 16, 1, 314, 0, 1, 0, 1, 0,  2, 0,  0,  0}},
    {"Reset longo (20 ciclos)",        {15, 16, 1, 315, 0, 1, 0, 1, 0,  2, 0,  0, 20}},
    {"Reset curto no meio da saida",   {16, 16, 1, 316, 0, 1, 0, 1, 1,  2, 2,  8,  0}},
    {"Consecutiva 1",                  {17, 16, 1, 317, 0, 2, 0, 2, 0,  2, 0,  0,  3}},
    {"Consecutiva 2",                  {18, 16, 1, 318, 0, 2, 0, 2, 0,  2, 0,  0,  3}},
};

#define N_DIR ((int)(sizeof(DIRECTED) / sizeof(DIRECTED[0])))

static int g_idx = 0, g_nrand = 100;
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
    if (seed == 0) seed = 0xC0FFEE03u;
    for (int i = 0; i < 4; i++) rng_seed(&g_rng[i], seed ^ (0x9E3779B9u * (uint32_t)(i + 1)));
    g_idx = 0;
    vpi_printf("Generator Receiver (C/VPI): %d dirigidos + %d aleatorios (seed %u)\n",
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
    int f[13];
    if (g_idx < N_DIR) {
        for (int i = 0; i < 13; i++) f[i] = DIRECTED[g_idx].f[i];
        g_idx++;
    } else if (g_idx < N_DIR + g_nrand) {
        int id = g_idx + 1;
        g_idx++;
        f[0] = id;
        f[1] = (rng_range(&g_rng[0], 0, 99) < 15) ? 17 : 16;
        f[2] = rng_range(&g_rng[0], 0, 6);
        f[3] = (int)(rng_next(&g_rng[0]) & 0x7FFFFFFFu);
        f[4] = rng_range(&g_rng[1], 0, 2);
        f[5] = f[4] + rng_range(&g_rng[1], 0, 3);
        f[6] = rng_range(&g_rng[1], 0, 2);
        f[7] = f[6] + rng_range(&g_rng[1], 0, 4);
        f[8] = rng_range(&g_rng[1], 0, 2);
        f[9] = f[8] + rng_range(&g_rng[1], 0, 5);
        int rp = rng_range(&g_rng[2], 0, 99);
        if (rp < 25) {
            f[10] = (rp < 13) ? 1 : 2;
            f[11] = rng_range(&g_rng[2], 1, 14);
        } else {
            f[10] = 0; f[11] = 0;
        }
        int rl = rng_range(&g_rng[3], 0, 99);
        f[12] = (rl < 15) ? 0 : (rl < 30 ? rng_range(&g_rng[3], 6, 15) : rng_range(&g_rng[3], 2, 4));
    } else {
        f[0] = -1;
        for (int i = 1; i < 13; i++) f[i] = 0;
    }
    for (int i = 0; i < 13; i++) put_int(it, f[i]);
    vpi_free_object(it);
    return 0;
}

static void reg_gen(void) {
    s_vpi_systf_data t1 = { vpiSysTask, 0, "$gen_receiver_init", gen_init, NULL, NULL, NULL };
    s_vpi_systf_data t2 = { vpiSysTask, 0, "$gen_receiver_next", gen_next, NULL, NULL, NULL };
    vpi_register_systf(&t1);
    vpi_register_systf(&t2);
}

void (*vlog_startup_routines[])(void) = { reg_gen, 0 };
