#include <vpi_user.h>
#include <stddef.h>

#define DEPTH 16
#define RX_WAIT_REQ 0
#define RX_WRITE    1
#define RX_ACK      2
#define RX_DONE_ST  3

static int state = RX_WAIT_REQ;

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

static PLI_INT32 golden_rx_entrada_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n    = get_int_arg(arg_iter);
    int in_req   = get_int_arg(arg_iter);
    int count    = get_int_arg(arg_iter);
    int out_done = get_int_arg(arg_iter);

    int exp_in_ack  = 0;
    int exp_wr_en   = 0;
    int exp_rx_done = 0;

    if (!rst_n) {
        state       = RX_WAIT_REQ;
        exp_in_ack  = 0;
        exp_wr_en   = 0;
        exp_rx_done = 0;
    } else {
        exp_in_ack  = (state == RX_ACK)     ? 1 : 0;
        exp_wr_en   = (state == RX_WRITE)   ? 1 : 0;
        exp_rx_done = (state == RX_DONE_ST) ? 1 : 0;

        if (state == RX_WAIT_REQ) {
            if (in_req && (count < DEPTH)) state = RX_WRITE;
        } else if (state == RX_WRITE) {
            state = RX_ACK;
        } else if (state == RX_ACK) {
            if (!in_req) {
                state = (count == DEPTH) ? RX_DONE_ST : RX_WAIT_REQ;
            }
        } else if (state == RX_DONE_ST) {
            (void)out_done; /* RX_DONE fica ativo até o reset */
        }
    }

    put_int_arg(arg_iter, exp_in_ack);
    put_int_arg(arg_iter, exp_wr_en);
    put_int_arg(arg_iter, exp_rx_done);
    vpi_free_object(arg_iter);

    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_model = {
        .type      = vpiSysTask,
        .tfname    = "$golden_rx_entrada",
        .calltf    = golden_rx_entrada_calltf,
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
