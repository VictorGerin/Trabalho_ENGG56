#include <stdlib.h>
#include <vpi_user.h>

#define MAX_QUEUES 16

typedef struct q_node {
    int            argc;
    int           *values;
    struct q_node *next;
} q_node_t;

typedef struct {
    q_node_t *head;
    q_node_t *tail;
    int       size;
} vpi_queue_t;

static vpi_queue_t queues[MAX_QUEUES];

static int get_int_arg(vpiHandle arg_h) {
    s_vpi_value val;
    val.format = vpiIntVal;
    vpi_get_value(arg_h, &val);
    return val.value.integer;
}

static void set_int_arg(vpiHandle arg_h, int value) {
    s_vpi_value val;
    val.format = vpiIntVal;
    val.value.integer = value;
    vpi_put_value(arg_h, &val, NULL, vpiNoDelay);
}

// $q_push(id, field0, field1, ...) - aceita qualquer quantidade de campos
static PLI_INT32 q_push_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h  = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);
    if (!arg_iter) return 0;

    vpiHandle h_id = vpi_scan(arg_iter);
    if (!h_id) return 0;
    int id = get_int_arg(h_id);
    if (id < 0 || id >= MAX_QUEUES) {
        vpi_free_object(arg_iter);
        return 0;
    }

    int cap = 4;
    int argc = 0;
    int *values = (int *)malloc((size_t)cap * sizeof(int));
    if (!values) {
        vpi_free_object(arg_iter);
        return 0;
    }

    vpiHandle h_arg;
    while ((h_arg = vpi_scan(arg_iter)) != NULL) {
        if (argc == cap) {
            cap *= 2;
            int *tmp = (int *)realloc(values, (size_t)cap * sizeof(int));
            if (!tmp) {
                free(values);
                vpi_free_object(arg_iter);
                return 0;
            }
            values = tmp;
        }
        values[argc++] = get_int_arg(h_arg);
    }

    q_node_t *node = (q_node_t *)malloc(sizeof(q_node_t));
    if (!node) {
        free(values);
        return 0;
    }
    node->argc   = argc;
    node->values = values;
    node->next   = NULL;

    if (queues[id].tail) {
        queues[id].tail->next = node;
    } else {
        queues[id].head = node;
    }
    queues[id].tail = node;
    queues[id].size++;
    return 0;
}

// $q_pop(id, var0, var1, ...) - preenche as variáveis na mesma ordem do push
static PLI_INT32 q_pop_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h  = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);
    if (!arg_iter) return 0;

    vpiHandle h_id = vpi_scan(arg_iter);
    if (!h_id) return 0;
    int id = get_int_arg(h_id);
    if (id < 0 || id >= MAX_QUEUES || !queues[id].head) {
        vpi_free_object(arg_iter);
        return 0;
    }

    q_node_t *node = queues[id].head;
    queues[id].head = node->next;
    if (!queues[id].head) {
        queues[id].tail = NULL;
    }
    queues[id].size--;

    int idx = 0;
    vpiHandle h_arg;
    while ((h_arg = vpi_scan(arg_iter)) != NULL) {
        if (idx < node->argc) {
            set_int_arg(h_arg, node->values[idx]);
        }
        idx++;
    }

    free(node->values);
    free(node);
    return 0;
}

// $q_clear(id)
static PLI_INT32 q_clear_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h  = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);
    if (!arg_iter) return 0;

    vpiHandle h_id = vpi_scan(arg_iter);
    vpi_free_object(arg_iter);

    int id = get_int_arg(h_id);
    if (id < 0 || id >= MAX_QUEUES) return 0;

    q_node_t *cur = queues[id].head;
    while (cur) {
        q_node_t *nxt = cur->next;
        free(cur->values);
        free(cur);
        cur = nxt;
    }
    queues[id].head = NULL;
    queues[id].tail = NULL;
    queues[id].size = 0;
    return 0;
}

// $q_empty(id) -> 1 se vazia, 0 caso contrario
static PLI_INT32 q_empty_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h  = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);
    int id = 0;
    if (arg_iter) {
        vpiHandle h_id = vpi_scan(arg_iter);
        vpi_free_object(arg_iter);
        id = get_int_arg(h_id);
    }

    s_vpi_value ret;
    ret.format = vpiIntVal;
    ret.value.integer = (id < 0 || id >= MAX_QUEUES || queues[id].size == 0) ? 1 : 0;
    vpi_put_value(systf_h, &ret, NULL, vpiNoDelay);
    return 0;
}

// $q_size(id) -> quantidade de itens
static PLI_INT32 q_size_calltf(PLI_BYTE8 *user_data) {
    (void)user_data;
    vpiHandle systf_h  = vpi_handle(vpiSysTfCall, NULL);
    vpiHandle arg_iter = vpi_iterate(vpiArgument, systf_h);
    int id = 0;
    if (arg_iter) {
        vpiHandle h_id = vpi_scan(arg_iter);
        vpi_free_object(arg_iter);
        id = get_int_arg(h_id);
    }

    s_vpi_value ret;
    ret.format = vpiIntVal;
    ret.value.integer = (id >= 0 && id < MAX_QUEUES) ? queues[id].size : 0;
    vpi_put_value(systf_h, &ret, NULL, vpiNoDelay);
    return 0;
}

static PLI_INT32 int_func_sizetf(PLI_BYTE8 *user_data) {
    (void)user_data;
    return 32;
}

static void register_vpi_queue(void) {
    s_vpi_systf_data tf;

    tf.type        = vpiSysTask;
    tf.sysfunctype = 0;
    tf.tfname      = "$q_push";
    tf.calltf      = q_push_calltf;
    tf.compiletf   = NULL;
    tf.sizetf      = NULL;
    tf.user_data   = NULL;
    vpi_register_systf(&tf);

    tf.tfname      = "$q_pop";
    tf.calltf      = q_pop_calltf;
    vpi_register_systf(&tf);

    tf.tfname      = "$q_clear";
    tf.calltf      = q_clear_calltf;
    vpi_register_systf(&tf);

    tf.type        = vpiSysFunc;
    tf.sysfunctype = vpiIntFunc;
    tf.tfname      = "$q_empty";
    tf.calltf      = q_empty_calltf;
    tf.sizetf      = int_func_sizetf;
    vpi_register_systf(&tf);

    tf.tfname      = "$q_size";
    tf.calltf      = q_size_calltf;
    vpi_register_systf(&tf);
}

void (*vlog_startup_routines[])(void) = {
    register_vpi_queue,
    0
};
