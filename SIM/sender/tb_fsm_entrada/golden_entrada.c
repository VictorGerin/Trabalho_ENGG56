#include <vpi_user.h>
#include <stddef.h>

#define WR_IDLE   2
#define WR_ACCEPT 0
#define WR_DONE   1

static int golden_state = WR_IDLE;
static int golden_total = 0; /* palavras aceitas no bloco */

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

static PLI_INT32 golden_entrada_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n      = get_int_arg(arg_iter);
    int in_valid   = get_int_arg(arg_iter);
    int next_count = get_int_arg(arg_iter);

    int exp_in_ready = 0;
    int exp_inc      = 0;
    int exp_wr_en    = 0;

    if (!rst_n) {
        golden_state = WR_IDLE;
        golden_total = 0;
        exp_in_ready = 0;
        exp_inc      = 0;
        exp_wr_en    = 0;
    } else {
        exp_in_ready = (golden_state == WR_ACCEPT) ? 1 : 0;
        (void)next_count;
        exp_inc      = (golden_state == WR_ACCEPT) && in_valid ? 1 : 0;
        exp_wr_en    = exp_inc;

        /* Bloco de 16 palavras por reset: após a 16ª fica em WR_DONE */
        if (golden_state == WR_IDLE) {
            golden_state = WR_ACCEPT;
        } else if (golden_state == WR_ACCEPT && exp_inc) {
            if (golden_total == 15) golden_state = WR_DONE;
            golden_total++;
        }
    }

    put_int_arg(arg_iter, exp_in_ready);
    put_int_arg(arg_iter, exp_inc);
    put_int_arg(arg_iter, exp_wr_en);
    vpi_free_object(arg_iter);

    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_model = {
        .type      = vpiSysTask,
        .tfname    = "$golden_entrada",
        .calltf    = golden_entrada_calltf,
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
