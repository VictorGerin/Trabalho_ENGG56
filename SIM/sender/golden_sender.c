#include <vpi_user.h>
#include <stddef.h>

/*
 * Modelo de referência (golden) do Sender em nível de TRANSAÇÃO.
 *
 * Uma transação = um bloco de 16 palavras entre dois resets.
 * O modelo não conhece ciclos de clock: só sabe que
 *   - no máximo 16 palavras podem ser aceitas na entrada (VALID/READY) por reset;
 *   - as palavras devem sair pelo REQ/ACK exatamente na mesma ordem.
 *
 * Uso: $golden_sender(cmd, data, r0, r1)
 *   cmd 0: reset do modelo                          (r0, r1 = 0)
 *   cmd 1: palavra aceita na entrada (data)         r0 = 1 se era permitido aceitar (total < 16)
 *   cmd 2: palavra transferida no REQ/ACK (data)    r0 = dado esperado, r1 = 1 se havia palavra pendente
 *   cmd 3: consulta de contadores                   r0 = palavras aceitas, r1 = palavras transferidas
 */

#define BLOCK 16

static int words[BLOCK];
static int in_total  = 0;
static int out_total = 0;

static int get_int_arg(vpiHandle arg_iter) {
    vpiHandle arg = vpi_scan(arg_iter);
    s_vpi_value val;
    val.format = vpiIntVal;
    vpi_get_value(arg, &val);
    return val.value.integer;
}

static void put_int_arg(vpiHandle arg_iter, int value) {
    vpiHandle arg = vpi_scan(arg_iter);
    s_vpi_value val;
    val.format = vpiIntVal;
    val.value.integer = value;
    vpi_put_value(arg, &val, NULL, vpiNoDelay);
}

static PLI_INT32 golden_sender_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h  = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int cmd  = get_int_arg(arg_iter);
    int data = get_int_arg(arg_iter) & 0xFFFF;
    int r0 = 0, r1 = 0;

    switch (cmd) {
    case 0:
        in_total  = 0;
        out_total = 0;
        break;
    case 1:
        if (in_total < BLOCK) {
            words[in_total++] = data;
            r0 = 1;
        } else {
            in_total++; /* conta a violação para o relatório */
            r0 = 0;
        }
        break;
    case 2:
        if (out_total < in_total && out_total < BLOCK) {
            r0 = words[out_total++];
            r1 = 1;
        } else {
            out_total++;
            r0 = 0;
            r1 = 0;
        }
        break;
    case 3:
        r0 = in_total;
        r1 = out_total;
        break;
    default:
        break;
    }

    put_int_arg(arg_iter, r0);
    put_int_arg(arg_iter, r1);
    vpi_free_object(arg_iter);
    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_model = {
        .type      = vpiSysTask,
        .tfname    = "$golden_sender",
        .calltf    = golden_sender_calltf,
        .compiletf = NULL,
        .sizetf    = NULL,
        .user_data = NULL
    };
    vpi_register_systf(&tf_model);
}

void (*vlog_startup_routines[])(void) = {
    register_golden_vpi,
    0
};
