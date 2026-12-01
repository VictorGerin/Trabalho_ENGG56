#include <vpi_user.h>
#include <stddef.h>
#include "../../common/vpi_rng.h"

/*
 * Generator do Sender em C (VPI).
 *
 *   $gen_sender_init(n_rand, seed)   prepara: casos dirigidos + n_rand aleatórios
 *   $gen_sender_next(ok, f0..f16)    devolve o próximo descritor (ok = 0 no fim)
 *
 * Campos (mesma ordem da fila VPI 0):
 *  0 id  1 n_words  2 data_mode  3 seed  4 gmin  5 gmax  6 rmin  7 rmax
 *  8 fmin  9 fmax  10 hold  11 rst_point  12 rst_arg  13 rst_len
 *  14 spurious  15 valid_at_rst  16 noise
 */

#define NF 17
enum { RST_NONE, RST_IN_K, RST_REQ_HI, RST_ACK_HI, RST_ACK_LO, RST_DONE };

typedef struct {
    const char *name;
    int n, mode, seed, gmin, gmax, rmin, rmax, fmin, fmax;
    int hold, rp, rarg, rlen, sp, var, noise;
} dcase_t;

/* Casos dirigidos */
static const dcase_t dcases[] = {
 /* nome                                        n  mode seed    gap     rise      fall    hold rst_point  arg len sp var noise */
 {"Nominal (sem intervalos)",                 16,0,0x1000, 0,0,   0,0,    0,0,     0,RST_NONE,0,3,0,0,0},
 {"Entrada rapida, ACK lento",                16,0,0x2000, 0,0,  10,20,  10,20,    0,RST_NONE,0,3,0,0,0},
 {"Entrada lenta, ACK rapido",                16,0,0x3000, 8,15,  0,0,    0,0,     0,RST_NONE,0,3,0,0,0},
 {"Memoria cheia (ACK so apos 16 palavras)",  16,0,0x4000, 0,0,   0,1,    0,1,    16,RST_NONE,0,3,0,0,0},
 {"Aleatorio seed A",                         16,1,0x1234, 0,6,   0,12,   0,12,    0,RST_NONE,0,3,0,0,1},
 {"Aleatorio seed B",                         16,1,0xBEEF, 0,6,   0,12,   0,12,    0,RST_NONE,0,3,0,0,1},
 {"Aleatorio seed C",                         16,1,0x0F0F, 0,3,   0,30,   0,30,    0,RST_NONE,0,3,0,0,1},
 {"Aleatorio seed D",                         16,1,0x7777, 0,20,  0,3,    0,3,     0,RST_NONE,0,3,0,0,1},
 {"ACK com atraso minimo",                    16,0,0x9000, 0,0,   0,0,    0,0,     0,RST_NONE,0,3,0,0,0},
 {"ACK muito lento (150-300 ciclos)",         16,0,0xA000, 0,2, 150,300,150,300,   0,RST_NONE,0,3,0,0,0},
 {"17 palavras (17a deve ser bloqueada)",     17,0,0xB000, 0,0,   2,4,    2,4,     0,RST_NONE,0,3,0,0,0},
 {"20 palavras com memoria cheia",            20,0,0xC000, 0,0,   0,0,    0,0,    16,RST_NONE,0,3,0,0,0},
 {"20 palavras com ACK rapido",               20,0,0xD000, 0,1,   0,0,    0,0,     0,RST_NONE,0,3,0,0,0},
 {"IN_VALID alto durante o reset",            16,0,0xE000, 0,0,   1,2,    1,2,     0,RST_NONE,0,5,0,1,0},
 {"Padrao 0x0000",                            16,2,0,      0,2,   0,3,    0,3,     0,RST_NONE,0,3,0,0,0},
 {"Padrao 0xFFFF",                            16,3,0,      0,2,   0,3,    0,3,     0,RST_NONE,0,3,0,0,0},
 {"Padrao 0xAAAA/0x5555",                     16,4,0,      0,2,   0,3,    0,3,     0,RST_NONE,0,3,0,0,0},
 {"Padrao walking-1",                         16,5,0,      0,2,   0,3,    0,3,     0,RST_NONE,0,3,0,0,0},
 {"Padrao walking-0",                         16,6,0,      0,2,   0,3,    0,3,     0,RST_NONE,0,3,0,0,0},
 {"DATA_IN com ruido fora do handshake",      16,0,0x5000, 2,5,   0,5,    0,5,     0,RST_NONE,0,3,0,0,1},
 {"Reset durante a captura (5 palavras)",     16,0,0x6000, 0,0,   0,0,    0,0,    16,RST_IN_K,5,3,0,0,0},
 {"Reset durante a captura (9 palavras)",     16,0,0x6100, 1,3,   2,4,    2,4,     0,RST_IN_K,9,3,0,0,0},
 {"Reset com REQ alto (antes do ACK)",        16,0,0x7000, 0,0,  10,10,   1,1,     0,RST_REQ_HI,3,3,0,0,0},
 {"Reset com ACK alto",                       16,0,0x7100, 0,0,   2,2,    6,6,     0,RST_ACK_HI,7,3,0,0,0},
 {"Reset esperando ACK cair",                 16,0,0x7200, 0,0,   1,1,   10,10,    0,RST_ACK_LO,10,3,0,0,0},
 {"Reset apos o fim do bloco",                16,0,0x8000, 0,0,   0,2,    0,2,     0,RST_DONE,0,3,0,0,0},
 {"Nova transacao completa apos resets",      16,1,0x4242, 0,4,   0,4,    0,4,     0,RST_NONE,0,3,0,0,0},
 {"Reset curto (pulso de 1 ns)",              16,0,0x8100, 0,0,   0,2,    0,2,     0,RST_NONE,0,0,0,0,0},
 {"Reset longo (50 ciclos)",                  16,0,0x8200, 0,0,   0,2,    0,2,     0,RST_NONE,0,50,0,0,0},
 {"Pulso de reset curto no meio da captura",  16,0,0x8300, 1,2,   0,2,    0,2,     0,RST_IN_K,6,0,0,0,0},
 {"Consecutiva 1",                            16,0,0x9100, 0,1,   0,1,    0,1,     0,RST_NONE,0,3,0,0,0},
 {"Consecutiva 2",                            16,0,0x9200, 0,1,   0,1,    0,1,     0,RST_NONE,0,3,0,0,0},
 {"Consecutiva 3",                            16,0,0x9300, 0,1,   0,1,    0,1,     0,RST_NONE,0,3,0,0,0},
 {"ACK falso sem REQ no inicio",              16,0,0xF000, 0,0,   0,2,    0,2,     0,RST_NONE,0,3,6,0,0},
 {"ACK demora a cair (40-60 ciclos)",         16,0,0xF100, 0,0,   0,1,   40,60,    0,RST_NONE,0,3,0,0,0},
};
#define N_DIRECTED ((int)(sizeof(dcases) / sizeof(dcases[0])))

static int   g_next  = 0;
static int   g_nrand = 0;
static rng_t g_rng;

static int rr(int lo, int hi) { return rng_range(&g_rng, lo, hi); }
static int chance(int pct)    { return rr(0, 99) < pct; }
static int imax(int a, int b) { return a > b ? a : b; }

/* Caso aleatório com restrições que garantem uma transação válida */
static void make_random(int *f) {
    f[1]  = chance(20) ? rr(17, 20) : 16;                    /* mais de 16 palavras */
    f[2]  = rr(0, 6);                                        /* padrão de dados */
    f[3]  = (int)(rng_next(&g_rng) & 0x7FFFFFFF) | 1;        /* semente != 0 */
    f[4]  = rr(0, 3);  f[5] = f[4] + rr(0, 12);              /* intervalo de entrada */
    f[6]  = rr(0, 3);  f[7] = f[6] + rr(0, 30);              /* subida do ACK */
    f[8]  = rr(0, 3);  f[9] = f[8] + rr(0, 30);              /* descida do ACK */
    f[10] = chance(20) ? 16 : 0;                             /* memória cheia */
    f[11] = RST_NONE; f[12] = 0;
    if (chance(40)) {                                        /* reset em algum ponto */
        f[11] = rr(RST_IN_K, RST_DONE);
        switch (f[11]) {
        case RST_IN_K:   f[12] = rr(1, 15); break;
        case RST_REQ_HI: f[12] = rr(0, 14); f[10] = 0;       /* janela REQ=1, ACK=0 */
                         f[6] = imax(f[6], 3); f[7] = imax(f[7], f[6]); break;
        case RST_ACK_HI: f[12] = rr(0, 14); f[10] = 0; break;
        case RST_ACK_LO: f[12] = rr(0, 14); f[10] = 0;       /* janela REQ=0, ACK=1 */
                         f[8] = imax(f[8], 3); f[9] = imax(f[9], f[8]); break;
        default: break;
        }
    }
    f[13] = chance(15) ? 0 : rr(1, 10);                      /* duração do reset (0 = 1 ns) */
    f[15] = chance(12);                                      /* IN_VALID alto no reset */
    f[14] = (!f[15] && chance(12)) ? rr(1, 6) : 0;           /* ACK falso (exclusivo) */
    f[16] = chance(50);                                      /* ruído em DATA_IN */
}

static int arg_int(vpiHandle it) {
    s_vpi_value v; v.format = vpiIntVal;
    vpi_get_value(vpi_scan(it), &v);
    return v.value.integer;
}
static void put_int(vpiHandle h, int x) {
    s_vpi_value v; v.format = vpiIntVal; v.value.integer = x;
    vpi_put_value(h, &v, NULL, vpiNoDelay);
}

static PLI_INT32 gen_init_calltf(PLI_BYTE8 *u) {
    (void)u;
    vpiHandle it = vpi_iterate(vpiArgument, vpi_handle(vpiSysTfCall, NULL));
    g_nrand = arg_int(it);
    unsigned seed = (unsigned)arg_int(it);
    vpi_free_object(it);
    rng_seed(&g_rng, seed);
    g_next = 0;
    vpi_printf("Generator (C/VPI): %d casos dirigidos + %d aleatorios (seed %u)\n",
               N_DIRECTED, g_nrand, seed);
    return 0;
}

static PLI_INT32 gen_next_calltf(PLI_BYTE8 *u) {
    (void)u;
    int f[NF] = {0};
    int ok = 1;

    if (g_next < N_DIRECTED) {
        const dcase_t *c = &dcases[g_next];
        int v[NF] = {0, c->n, c->mode, c->seed, c->gmin, c->gmax, c->rmin, c->rmax,
                     c->fmin, c->fmax, c->hold, c->rp, c->rarg, c->rlen, c->sp, c->var, c->noise};
        for (int i = 0; i < NF; i++) f[i] = v[i];
        vpi_printf("  [%3d] %s\n", g_next + 1, c->name);
    } else if (g_next < N_DIRECTED + g_nrand) {
        make_random(f);
    } else {
        ok = 0;
    }
    if (ok) f[0] = ++g_next;           /* id sequencial a partir de 1 */

    vpiHandle it = vpi_iterate(vpiArgument, vpi_handle(vpiSysTfCall, NULL));
    put_int(vpi_scan(it), ok);
    for (int i = 0; i < NF; i++) {
        vpiHandle h = vpi_scan(it);
        if (!h) break;
        put_int(h, f[i]);
    }
    vpi_free_object(it);
    return 0;
}

static void register_gen(void) {
    s_vpi_systf_data t;
    t.type = vpiSysTask; t.sysfunctype = 0;
    t.compiletf = NULL; t.sizetf = NULL; t.user_data = NULL;
    t.tfname = "$gen_sender_init"; t.calltf = gen_init_calltf; vpi_register_systf(&t);
    t.tfname = "$gen_sender_next"; t.calltf = gen_next_calltf; vpi_register_systf(&t);
}

void (*vlog_startup_routines[])(void) = { register_gen, 0 };
