`timescale 1ns / 1ps

// 1. Barramento VALID / READY (entrada do Sender)
typedef struct packed {
    logic        valid;
    logic [15:0] data;
} valid_ready_m2s_t;

typedef struct packed {
    logic        ready;
} valid_ready_s2m_t;

// 2. Barramento REQ / ACK (interconexão Sender <-> Receiver)
typedef struct packed {
    logic        req;
    logic [15:0] data;
} req_ack_m2s_t;

typedef struct packed {
    logic        ack;
} req_ack_s2m_t;

// 3. Barramento de saída do Receiver
typedef struct packed {
    logic        rx_done;
    logic [15:0] data_out;
    logic        out_valid;
    logic        out_done;
} rx_out_m2s_t;

typedef struct packed {
    logic        out_ready;
} rx_out_s2m_t;
