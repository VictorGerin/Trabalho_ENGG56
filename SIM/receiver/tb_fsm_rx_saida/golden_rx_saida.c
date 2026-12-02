#include <vpi_user.h>
#include <stddef.h>

#define TX_IDLE  0
#define TX_VALID 1
#define TX_DONE  2

static int state = TX_IDLE;
static int data_out_reg = 0;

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

static PLI_INT32 golden_rx_saida_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n        = get_int_arg(arg_iter);
    int rx_done      = get_int_arg(arg_iter);
    int out_ready    = get_int_arg(arg_iter);
    int count        = get_int_arg(arg_iter);
    int bram_rd_data = get_int_arg(arg_iter);

    int exp_out_valid = 0;
    int exp_out_done  = 0;
    int exp_rd_en       = 0;
    int exp_data_out  = 0;

    if (!rst_n) {
        state         = TX_IDLE;
        data_out_reg  = 0;
        exp_out_valid = 0;
        exp_out_done  = 0;
        exp_rd_en       = 0;
        exp_data_out  = 0;
    } else {
        exp_out_valid = (state == TX_VALID) ? 1 : 0;
        exp_out_done  = (state == TX_DONE)  ? 1 : 0;
        exp_rd_en       = (state == TX_VALID) && out_ready && (count > 0);
        exp_data_out  = data_out_reg;

        int next_state = state;
        if (state == TX_IDLE) {
            if (rx_done && (count > 0)) next_state = TX_VALID;
        } else if (state == TX_VALID) {
            if (exp_rd_en && (count == 1)) next_state = TX_DONE;
        } else if (state == TX_DONE) {
            next_state = TX_IDLE;
        }

        if ((state == TX_IDLE && rx_done && (count > 0)) ||
            (state == TX_VALID && exp_rd_en && (count > 1))) {
            data_out_reg = bram_rd_data;
        }

        state = next_state;
    }

    put_int_arg(arg_iter, exp_out_valid);
    put_int_arg(arg_iter, exp_out_done);
    put_int_arg(arg_iter, exp_rd_en);
    put_int_arg(arg_iter, exp_data_out);
    vpi_free_object(arg_iter);

    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_model = {
        .type      = vpiSysTask,
        .tfname    = "$golden_rx_saida",
        .calltf    = golden_rx_saida_calltf,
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
