#include <vpi_user.h>
#include <stdio.h>

#define WR_ACCEPT 0
#define WR_FULL   1

static int golden_state = WR_ACCEPT;
static int pass_count   = 0;
static int fail_count   = 0;

static int get_int_arg(vpiHandle arg_iter) {
    vpiHandle arg = vpi_scan(arg_iter);
    s_vpi_value val;
    val.format = vpiIntVal;
    vpi_get_value(arg, &val);
    return val.value.integer;
}

static PLI_INT32 golden_check_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);

    int rst_n      = get_int_arg(arg_iter);
    int in_valid   = get_int_arg(arg_iter);
    int next_count = get_int_arg(arg_iter);
    int in_ready   = get_int_arg(arg_iter);
    int inc        = get_int_arg(arg_iter);
    int wr_en      = get_int_arg(arg_iter);
    vpi_free_object(arg_iter);

    if (!rst_n) {
        golden_state = WR_ACCEPT;
        return 0;
    }

    int exp_in_ready = (golden_state == WR_ACCEPT) ? 1 : 0;
    int exp_inc      = (golden_state == WR_ACCEPT) && in_valid && (next_count <= 16) ? 1 : 0;
    int exp_wr_en    = exp_inc;

    if (in_ready == exp_in_ready && inc == exp_inc && wr_en == exp_wr_en) {
        pass_count++;
    } else {
        fail_count++;
        vpi_printf("[VPI FAIL] state=%d in_valid=%d next_count=%d | got(ready=%d inc=%d wr_en=%d) exp(ready=%d inc=%d wr_en=%d)\n",
                   golden_state, in_valid, next_count,
                   in_ready, inc, wr_en,
                   exp_in_ready, exp_inc, exp_wr_en);
    }

    if (golden_state == WR_ACCEPT) {
        if (exp_inc && (next_count == 16)) {
            golden_state = WR_FULL;
        }
    } else {
        if (next_count < 16) {
            golden_state = WR_ACCEPT;
        }
    }

    return 0;
}

static PLI_INT32 golden_summary_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpi_printf("Resumo VPI: PASS=%d, FAIL=%d\n", pass_count, fail_count);
    if (fail_count == 0) {
        vpi_printf("TESTBENCH PASSED\n");
    } else {
        vpi_printf("TESTBENCH FAILED\n");
    }
    return 0;
}

static void register_golden_vpi(void) {
    s_vpi_systf_data tf_check = {
        .type      = vpiSysTask,
        .tfname    = "$golden_check",
        .calltf    = golden_check_calltf,
        .compiletf = NULL,
        .sizetf    = NULL,
        .user_data = NULL
    };
    vpi_register_systf(&tf_check);

    s_vpi_systf_data tf_summary = {
        .type      = vpiSysTask,
        .tfname    = "$golden_summary",
        .calltf    = golden_summary_calltf,
        .compiletf = NULL,
        .sizetf    = NULL,
        .user_data = NULL
    };
    vpi_register_systf(&tf_summary);
}

void (*vlog_startup_routines[])(void) = {
    register_golden_vpi,
    0
};
