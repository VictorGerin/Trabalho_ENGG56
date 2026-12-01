#include <vpi_user.h>
#include <stddef.h>

#define DEPTH 16

static int queue[DEPTH];
static int q_head  = 0;
static int q_tail  = 0;
static int q_count = 0;
static int in_total = 0; /* palavras aceitas no bloco (máx. 16 por reset) */

static int out_req_reg  = 0;
static int wait_ack_low = 0;
static int out_data_reg = 0;
static int ack_ff1      = 0;
static int ack_sync     = 0;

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

// Modelo comportamental do sender com a mesma interface do DUT:
// Entradas: rst_n, in_valid, in_data, out_ack
// Saídas:   exp_in_ready, exp_out_req, exp_out_data
static PLI_INT32 golden_sender_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n    = get_int_arg(arg_iter);
    int in_valid = get_int_arg(arg_iter);
    int in_data  = get_int_arg(arg_iter);
    int out_ack  = get_int_arg(arg_iter);

    int exp_in_ready = 1;
    int exp_out_req  = 0;
    int exp_out_data = 0;

    if (!rst_n) {
        q_head       = 0;
        q_tail       = 0;
        q_count      = 0;
        in_total     = 0;
        out_req_reg  = 0;
        wait_ack_low = 0;
        out_data_reg = 0;
        ack_ff1      = 0;
        ack_sync     = 0;
    } else {
        exp_in_ready = (in_total < DEPTH) ? 1 : 0;
        exp_out_req  = out_req_reg;
        exp_out_data = out_data_reg;

        int in_fire  = in_valid && exp_in_ready;
        int out_fire = out_req_reg && ack_sync && (q_count > 0);
        int prev_count = q_count;

        if (out_fire) {
            q_head = (q_head + 1) % DEPTH;
            q_count--;
            out_req_reg  = 0;
            wait_ack_low = 1;
        } else if (wait_ack_low) {
            if (!ack_sync) {
                wait_ack_low = 0;
                if (prev_count > 0) {
                    out_req_reg  = 1;
                    out_data_reg = queue[q_head];
                }
            }
        } else if (!out_req_reg && (prev_count > 0)) {
            out_req_reg  = 1;
            out_data_reg = queue[q_head];
        }

        if (in_fire) {
            queue[q_tail] = in_data;
            q_tail = (q_tail + 1) % DEPTH;
            q_count++;
            in_total++;
        }

        ack_sync = ack_ff1;
        ack_ff1  = out_ack;
    }

    put_int_arg(arg_iter, exp_in_ready);
    put_int_arg(arg_iter, exp_out_req);
    put_int_arg(arg_iter, exp_out_data);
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
