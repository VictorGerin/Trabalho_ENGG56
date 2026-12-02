#include <vpi_user.h>
#include <stdio.h>
#include <stdint.h>
#include "../../common/vpi_rng.h"

/*
 * Descritor de transacao para tb_fsm_rx_entrada_moore (11 campos):
 *  0: id            (1..N; -1 = fim)
 *  1: n_words       (quantos handshakes REQ enviar; >16 testa bloqueio em RX_DONE)
 *  2: req_hi_min    (ciclos extras mantendo REQ=1 apos ACK=1)
 *  3: req_hi_max
 *  4: req_lo_min    (ciclos com REQ=0 entre palavras)
 *  5: req_lo_max
 *  6: rst_point     (0=nenhum, 1=apos k palavras, 2=em RX_ACK)
 *  7: rst_arg       (k)
 *  8: rst_len       (ciclos de reset; 0 = pulso curto assincrono de 1 ns)
 *  9: req_at_rst    (1 = REQ=1 durante o reset inicial)
 * 10: seed
 */

typedef struct {
    const char *name;
    int f[11];
} txn_t;

static const txn_t DIRECTED[] = {
    {"Nominal 16 palavras",        { 1, 16, 0, 0, 0, 0, 0, 0,  3, 0, 101}},
    {"REQ lento subida/descida",   { 2, 16, 2, 5, 2, 5, 0, 0,  3, 0, 102}},
    {"Gaps longos entre REQs",     { 3, 16, 0, 2, 5,12, 0, 0,  3, 0, 103}},
    {"17o REQ bloqueado (RX_DONE)",{ 4, 17, 0, 1, 0, 1, 0, 0,  3, 0, 104}},
    {"20 REQs rajada",             { 5, 20, 0, 0, 0, 0, 0, 0,  3, 0, 105}},
    {"REQ alto no reset",          { 6, 16, 0, 1, 0, 1, 0, 0,  4, 1, 106}},
    {"Reset apos 1 palavra",       { 7, 16, 0, 1, 0, 1, 1, 1,  3, 0, 107}},
    {"Reset apos 8 palavras",      { 8, 16, 0, 2, 0, 2, 1, 8,  3, 0, 108}},
    {"Reset apos 15 palavras",     { 9, 16, 0, 1, 0, 1, 1,15,  3, 0, 109}},
    {"Reset em RX_ACK",            {10, 16, 2, 4, 0, 1, 2, 5,  3, 0, 110}},
    {"Reset curto (1 ns)",         {11, 16, 0, 1, 0, 1, 0, 0,  0, 0, 111}},
    {"Reset longo (15 ciclos)",    {12, 16, 0, 1, 0, 1, 0, 0, 15, 0, 112}},
    {"Reset curto no meio",        {13, 16, 0, 1, 0, 1, 1, 6,  0, 0, 113}},
    {"Consecutiva 1",              {14, 16, 0, 2, 0, 2, 0, 0,  3, 0, 114}},
    {"Consecutiva 2",              {15, 16, 0, 2, 0, 2, 0, 0,  3, 0, 115}},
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
    if (seed == 0) seed = 0xC0FFEE01u;
    for (int i = 0; i < 4; i++) rng_seed(&g_rng[i], seed ^ (0x9E3779B9u * (uint32_t)(i + 1)));
    g_idx = 0;
    vpi_printf("Generator FSM RX Entrada (C/VPI): %d dirigidos + %d aleatorios (seed %u)\n",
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
    int f[11];
    if (g_idx < N_DIR) {
        for (int i = 0; i < 11; i++) f[i] = DIRECTED[g_idx].f[i];
        g_idx++;
    } else if (g_idx < N_DIR + g_nrand) {
        int id = g_idx + 1;
        g_idx++;
        f[0] = id;
        f[1] = (rng_range(&g_rng[0], 0, 99) < 20) ? rng_range(&g_rng[0], 17, 20) : 16;
        f[2] = rng_range(&g_rng[1], 0, 2);
        f[3] = f[2] + rng_range(&g_rng[1], 0, 4);
        f[4] = rng_range(&g_rng[1], 0, 3);
        f[5] = f[4] + rng_range(&g_rng[1], 0, 5);
        int rp = rng_range(&g_rng[2], 0, 99);
        if (rp < 25) {
            f[6] = (rp < 15) ? 1 : 2;
            f[7] = rng_range(&g_rng[2], 1, 15);
            if (f[6] == 2 && f[2] < 1) { f[2] = 1; if (f[3] < 2) f[3] = 2; }
        } else {
            f[6] = 0; f[7] = 0;
        }
        int rl = rng_range(&g_rng[3], 0, 99);
        f[8] = (rl < 15) ? 0 : (rl < 30 ? rng_range(&g_rng[3], 6, 15) : rng_range(&g_rng[3], 2, 4));
        f[9] = (rng_range(&g_rng[3], 0, 99) < 15) ? 1 : 0;
        f[10] = (int)(rng_next(&g_rng[0]) & 0x7FFFFFFFu);
    } else {
        f[0] = -1;
        for (int i = 1; i < 11; i++) f[i] = 0;
    }
    for (int i = 0; i < 11; i++) put_int(it, f[i]);
    vpi_free_object(it);
    return 0;
}

static void reg_gen(void) {
    s_vpi_systf_data t1 = { vpiSysTask, 0, "$gen_fsm_rx_entrada_init", gen_init, NULL, NULL, NULL };
    s_vpi_systf_data t2 = { vpiSysTask, 0, "$gen_fsm_rx_entrada_next", gen_next, NULL, NULL, NULL };
    vpi_register_systf(&t1);
    vpi_register_systf(&t2);
}

void (*vlog_startup_routines[])(void) = { reg_gen, 0 };
