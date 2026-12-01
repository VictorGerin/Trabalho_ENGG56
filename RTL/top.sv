`timescale 1ns / 1ps

module top #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic              CLK_A,
    input  logic              CLK_B,
    input  logic              RST_N,      // reset global ativo baixo

    // Entrada do Sender (VALID / READY - domínio CLK_A)
    input  logic [DATA_W-1:0] DATA_IN,
    input  logic              IN_VALID,
    output logic              IN_READY,

    // Saída do Receiver (VALID / READY - domínio CLK_B)
    output logic              RX_DONE,
    output logic [DATA_W-1:0] DATA_OUT,
    output logic              OUT_VALID,
    input  logic              OUT_READY,
    output logic              OUT_DONE
);
    // Reset bridge: assertion assíncrona, deassertion síncrona por domínio
    logic rst_n_sender_ff1, rst_n_sender;
    logic rst_n_receiver_ff1, rst_n_receiver;

    always_ff @(posedge CLK_A or negedge RST_N) begin
        if (!RST_N) begin
            rst_n_sender_ff1 <= 1'b0;
            rst_n_sender     <= 1'b0;
        end else begin
            rst_n_sender_ff1 <= 1'b1;
            rst_n_sender     <= rst_n_sender_ff1;
        end
    end

    always_ff @(posedge CLK_B or negedge RST_N) begin
        if (!RST_N) begin
            rst_n_receiver_ff1 <= 1'b0;
            rst_n_receiver     <= 1'b0;
        end else begin
            rst_n_receiver_ff1 <= 1'b1;
            rst_n_receiver     <= rst_n_receiver_ff1;
        end
    end

    // Ligação interna REQ / ACK entre Sender e Receiver
    logic              link_req;
    logic [DATA_W-1:0] link_data;
    logic              link_ack;

    sender #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_sender (
        .clk      (CLK_A),
        .rst_n    (rst_n_sender),
        .in_valid (IN_VALID),
        .data_in  (DATA_IN),
        .in_ready (IN_READY),
        .out_req  (link_req),
        .out_data (link_data),
        .out_ack  (link_ack)
    );

    receiver #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_receiver (
        .clk       (CLK_B),
        .rst_n     (rst_n_receiver),
        .in_req    (link_req),
        .in_data   (link_data),
        .in_ack    (link_ack),
        .rx_done   (RX_DONE),
        .data_out  (DATA_OUT),
        .out_valid (OUT_VALID),
        .out_ready (OUT_READY),
        .out_done  (OUT_DONE)
    );
endmodule
