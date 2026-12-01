`timescale 1ns / 1ps

// 1. Barramento de entrada do Sender (VALID / READY)
interface valid_ready_if #(
    parameter int DATA_W = 16
);
    logic              valid;
    logic              ready;
    logic [DATA_W-1:0] data;
endinterface

// 2. Barramento de interconexão Sender <-> Receiver (REQ / ACK)
interface req_ack_if #(
    parameter int DATA_W = 16
);
    logic              req;
    logic              ack;
    logic [DATA_W-1:0] data;
endinterface

// 3. Barramento de saída do Receiver (VALID / READY + RX_DONE / OUT_DONE)
interface rx_out_if #(
    parameter int DATA_W = 16
);
    logic              rx_done;
    logic              out_ready;
    logic [DATA_W-1:0] data_out;
    logic              out_valid;
    logic              out_done;
endinterface
