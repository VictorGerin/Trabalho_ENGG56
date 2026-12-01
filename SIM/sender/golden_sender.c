#include <vpi_user.h>
#include <stddef.h>

#define DEPTH     16
#define WR_ACCEPT 0
#define WR_FULL   1
#define RD_IDLE   0
#define RD_REQ    1

static int bram[DEPTH];
static int wr_ptr = 0;
static int rd_ptr = 0;
static int count  = 0;

static int fsm_in_state  = WR_ACCEPT;
static int fsm_out_state = RD_IDLE;
static int out_data_reg  = 0;
static int out_ack_ff1   = 0;
static int out_ack_sync  = 0;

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
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n    = get_int_arg(arg_iter);
    int in_valid = get_int_arg(arg_iter);
    int in_data  = get_int_arg(arg_iter);
    int out_ack  = get_int_arg(arg_iter);

    int exp_in_ready = 0;
    int exp_out_req  = 0;
    int exp_out_data = 0;

    if (!rst_n) {
        wr_ptr        = 0;
        rd_ptr        = 0;
        count         = 0;
        fsm_in_state  = WR_ACCEPT;
        fsm_out_state = RD_IDLE;
        out_data_reg  = 0;
        out_ack_ff1   = 0;
        out_ack_sync  = 0;

        exp_in_ready = 1;
        exp_out_req  = 0;
        exp_out_data = 0;
    } else {
        exp_in_ready = (fsm_in_state == WR_ACCEPT) ? 1 : 0;
        exp_out_req  = (fsm_out_state == RD_REQ) ? 1 : 0;
        exp_out_data = out_data_reg;

        int dec = (fsm_out_state == RD_REQ) && out_ack_sync && (count > 0);
        int inc = (fsm_in_state == WR_ACCEPT) && in_valid;
        int wr_en = inc;

        int next_count = count;
        if (inc && !dec) {
            next_count = (count < DEPTH) ? (count + 1) : count;
        } else if (!inc && dec) {
            next_count = (count > 0) ? (count - 1) : count;
        }

        int eff_rd_addr  = dec ? ((rd_ptr + 1) & 0xF) : rd_ptr;
        int bram_rd_data = bram[eff_rd_addr];

        // Próximo estado FSM entrada
        if (fsm_in_state == WR_ACCEPT) {
            if (inc && (next_count == DEPTH)) {
                fsm_in_state = WR_FULL;
            }
        } else {
            if (next_count < DEPTH) {
                fsm_in_state = WR_ACCEPT;
            }
        }

        // Próximo estado FSM saída
        int load_data = 0;
        if (fsm_out_state == RD_IDLE) {
            if (count > 0) {
                fsm_out_state = RD_REQ;
                load_data = 1;
            }
        } else {
            if (dec) {
                if (next_count > 0) {
                    fsm_out_state = RD_REQ;
                    load_data = 1;
                } else {
                    fsm_out_state = RD_IDLE;
                }
            }
        }

        if (load_data) {
            out_data_reg = bram_rd_data;
        }

        count = next_count;
        if (wr_en) {
            bram[wr_ptr] = in_data;
            wr_ptr = (wr_ptr + 1) & 0xF;
        }
        if (dec) {
            rd_ptr = (rd_ptr + 1) & 0xF;
        }

        out_ack_sync = out_ack_ff1;
        out_ack_ff1  = out_ack;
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
