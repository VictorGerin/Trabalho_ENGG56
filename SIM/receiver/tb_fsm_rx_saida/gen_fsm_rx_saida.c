#include <vpi_user.h>
#include <stdio.h>
#include <stdint.h>
#include "../../common/vpi_rng.h"

/*
 * Descritor de transacao para tb_fsm_rx_saida_moore (10 campos):
 *  0: id             (1..N; -1 = fim)
 *  1: n_words        (count inicial: 0..16)
 *  2: rdy_gap_min    (ciclos com out_ready=0 entre aceites)
 *  3: rdy_gap_max
 *  4: rx_done_delay  (ciclos apos reset antes de subir rx_done)
 *  5: rst_point      (0=nenhum, 1=apos k palavras lidas, 2=em TX_DONE)
 *  6: rst_arg        (k)
 *  7: rst_len        (ciclos de reset; 0 = pulso curto 1 ns)
 *  8: rdy_at_rst     (1 = out_ready=1 durante reset e antes de rx_done)
 *  9: seed
 */

typedef struct {
    const char *name;
    int f[10];
} txn_t;

static const txn_t DIRECTED[] = {
    {"Nominal 16 palavras",         { 1, 16, 0,  0, 1, 0,  0,  3, 0, 201}},
    {"Backpressure pequeno (1-3)",  { 2, 16, 1,  3, 1, 0,  0,  3, 0, 202}},
    {"Backpressure grande (5-12)",  { 3, 16, 5, 12, 1, 0,  0,  3, 0, 203}},
    {"rx_done atrasado (10 ciclos)",{ 4, 16, 0,  1,10, 0,  0,  3, 1, 204}},
    {"Apenas 1 palavra",            { 5,  1, 0,  0, 1, 0,  0,  3, 0, 205}},
    {"count=0 com rx_done=1",       { 6,  0, 0,  0, 1, 0,  0,  3, 1, 206}},
    {"Reset apos 1 palavra",        { 7, 16, 0,  1, 1, 1,  1,  3, 0, 207}},
    {"Reset apos 8 palavras",       { 8, 16, 0,  2, 1, 1,  8,  3, 0, 208}},
    {"Reset em TX_DONE",            { 9, 16, 0,  1, 1, 2,  0,  3, 0, 209}},
    {"Reset curto (1 ns)",          {10, 16, 0,  1, 1, 0,  0,  0, 0, 210}},
    {"Reset longo (15 ciclos)",     {11, 16, 0,  1, 1, 0,  0, 15, 0, 211}},
    {"Consecutiva 1",               {12, 16, 0,  2, 2, 0,  0,  3, 0, 212}},
    {"Consecutiva 2",               {13, 16, 0,  2, 2, 0,  0,  3, 0, 213}},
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
    if (seed == 0) seed = 0xC0FFEE02u;
    for (int i = 0; i < 4; i++) rng_seed(&g_rng[i], seed ^ (0x9E3779B9u * (uint32_t)(i + 1)));
    g_idx = 0;
    vpi_printf("Generator FSM RX Saida (C/VPI): %d dirigidos + %d aleatorios (seed %u)\n",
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
    int f[10];
    if (g_idx < N_DIR) {
        for (int i = 0; i < 10; i++) f[i] = DIRECTED[g_idx].f[i];
        g_idx++;
    } else if (g_idx < N_DIR + g_nrand) {
        int id = g_idx + 1;
        g_idx++;
        f[0] = id;
        int nw = rng_range(&g_rng[0], 0, 99);
        f[1] = (nw < 5) ? 0 : (nw < 20 ? rng_range(&g_rng[0], 1, 15) : 16);
        f[2] = rng_range(&g_rng[1], 0, 2);
        f[3] = f[2] + rng_range(&g_rng[1], 0, 6);
        f[4] = rng_range(&g_rng[1], 1, 6);
        int rp = rng_range(&g_rng[2], 0, 99);
        if (f[1] > 1 && rp < 25) {
            f[5] = (rp < 18) ? 1 : 2;
            f[6] = (f[5] == 1) ? rng_range(&g_rng[2], 1, f[1] - 1) : 0;
        } else {
            f[5] = 0; f[6] = 0;
        }
        int rl = rng_range(&g_rng[3], 0, 99);
        f[7] = (rl < 15) ? 0 : (rl < 30 ? rng_range(&g_rng[3], 6, 15) : rng_range(&g_rng[3], 2, 4));
        f[8] = (rng_range(&g_rng[3], 0, 99) < 20) ? 1 : 0;
        f[9] = (int)(rng_next(&g_rng[0]) & 0x7FFFFFFFu);
    } else {
        f[0] = -1;
        for (int i = 1; i < 10; i++) f[i] = 0;
    }
    for (int i = 0; i < 10; i++) put_int(it, f[i]);
    vpi_free_object(it);
    return 0;
}

static void reg_gen(void) {
    s_vpi_systf_data t1 = { vpiSysTask, 0, "$gen_fsm_rx_saida_init", gen_init, NULL, NULL, NULL };
    s_vpi_systf_data t2 = { vpiSysTask, 0, "$gen_fsm_rx_saida_next", gen_next, NULL, NULL, NULL };
    vpi_register_systf(&t1);
    vpi_register_systf(&t2);
}

void (*vlog_startup_routines[])(void) = { reg_gen, 0 };
