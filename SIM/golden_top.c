#include <vpi_user.h>
#include <stddef.h>

#define QUEUE_MAX 256

static int queue[QUEUE_MAX];
static int q_head  = 0;
static int q_tail  = 0;
static int q_count = 0;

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

// Modelo comportamental puro (FIFO):
// - Quando in_fire (in_valid && in_ready) == 1: enfileira in_data.
// - Quando out_fire (out_valid && out_ready) == 1: desenfileira e retorna exp_data e exp_ok.
static PLI_INT32 golden_top_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n    = get_int_arg(arg_iter);
    int in_fire  = get_int_arg(arg_iter);
    int in_data  = get_int_arg(arg_iter);
    int out_fire = get_int_arg(arg_iter);

    int exp_data = 0;
    int exp_ok   = 1;

    if (!rst_n) {
        q_head  = 0;
        q_tail  = 0;
        q_count = 0;
    } else {
        if (in_fire) {
            if (q_count < QUEUE_MAX) {
                queue[q_tail] = in_data;
                q_tail = (q_tail + 1) % QUEUE_MAX;
                q_count++;
            } else {
                exp_ok = 0;
            }
        }

        if (out_fire) {
            if (q_count > 0) {
                exp_data = queue[q_head];
                q_head = (q_head + 1) % QUEUE_MAX;
                q_count--;
            } else {
                exp_ok = 0;
            }
        }
    }

    put_int_arg(arg_iter, exp_data);
    put_int_arg(arg_iter, exp_ok);
    vpi_free_object(arg_iter);

    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_model = {
        .type      = vpiSysTask,
        .tfname    = "$golden_top",
        .calltf    = golden_top_calltf,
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
