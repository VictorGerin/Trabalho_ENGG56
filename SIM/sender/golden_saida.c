#include <vpi_user.h>
#include <stddef.h>

#define RD_IDLE 0
#define RD_REQ  1
#define RD_WAIT_ACK_LOW 2

static int golden_state = RD_IDLE;
static int golden_out_data = 0;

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

static PLI_INT32 golden_saida_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n        = get_int_arg(arg_iter);
    int out_ack      = get_int_arg(arg_iter);
    int count        = get_int_arg(arg_iter);
    int next_count   = get_int_arg(arg_iter);
    int bram_rd_data = get_int_arg(arg_iter);

    int exp_out_req  = 0;
    int exp_dec      = 0;
    int exp_rd_en    = 0;
    int exp_out_data = 0;

    if (!rst_n) {
        golden_state    = RD_IDLE;
        golden_out_data = 0;
        exp_out_req     = 0;
        exp_dec         = 0;
        exp_rd_en       = 0;
        exp_out_data    = 0;
    } else {
        exp_out_req  = (golden_state == RD_REQ) ? 1 : 0;
        exp_dec      = (golden_state == RD_REQ) && out_ack && (count > 0) ? 1 : 0;
        exp_out_data = golden_out_data;

        int next_state = golden_state;
        int load_data  = 0;

        if (golden_state == RD_IDLE) {
            if (count > 0) {
                next_state = RD_REQ;
                load_data  = 1;
            }
        } else if (golden_state == RD_REQ) {
            if (exp_dec) next_state = RD_WAIT_ACK_LOW;   /* fase 2: ACK=1 */
        } else { /* RD_WAIT_ACK_LOW: fase 4, espera ACK=0 */
            if (!out_ack) {
                if (count > 0) { next_state = RD_REQ; load_data = 1; }
                else           { next_state = RD_IDLE; }
            }
        }
        (void)next_count;

        exp_rd_en    = load_data;
        golden_state = next_state;
        if (load_data) {
            golden_out_data = bram_rd_data;
        }
    }

    put_int_arg(arg_iter, exp_out_req);
    put_int_arg(arg_iter, exp_dec);
    put_int_arg(arg_iter, exp_rd_en);
    put_int_arg(arg_iter, exp_out_data);
    vpi_free_object(arg_iter);

    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_model = {
        .type      = vpiSysTask,
        .tfname    = "$golden_saida",
        .calltf    = golden_saida_calltf,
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
