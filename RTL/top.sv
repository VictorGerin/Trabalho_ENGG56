`timescale 1ns / 1ps

module top #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic             clk_a,
    input  logic             clk_b,
    input  logic             rst_n,

    // Barramento de entrada do Sender (VALID / READY - domínio clk_a)
    input  valid_ready_m2s_t valid_ready_in_m2s,
    output valid_ready_s2m_t valid_ready_in_s2m,

    // Barramento de saída do Receiver (domínio clk_b)
    output rx_out_m2s_t      rx_out_m2s,
    input  rx_out_s2m_t      rx_out_s2m
);
    // Reset bridge: assertion assíncrona, deassertion síncrona por domínio
    logic rst_n_sender_ff1, rst_n_sender;
    logic rst_n_receiver_ff1, rst_n_receiver;

    always_ff @(posedge clk_a or negedge rst_n) begin
        if (!rst_n) begin
            rst_n_sender_ff1 <= 1'b0;
            rst_n_sender     <= 1'b0;
        end else begin
            rst_n_sender_ff1 <= 1'b1;
            rst_n_sender     <= rst_n_sender_ff1;
        end
    end

    always_ff @(posedge clk_b or negedge rst_n) begin
        if (!rst_n) begin
            rst_n_receiver_ff1 <= 1'b0;
            rst_n_receiver     <= 1'b0;
        end else begin
            rst_n_receiver_ff1 <= 1'b1;
            rst_n_receiver     <= rst_n_receiver_ff1;
        end
    end

    // Barramento interno REQ / ACK entre Sender e Receiver
    req_ack_m2s_t req_ack_link_m2s;
    req_ack_s2m_t req_ack_link_s2m;

    sender #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_sender (
        .clk                (clk_a),
        .rst_n              (rst_n_sender),
        .valid_ready_in_m2s (valid_ready_in_m2s),
        .valid_ready_in_s2m (valid_ready_in_s2m),
        .req_ack_out_m2s    (req_ack_link_m2s),
        .req_ack_out_s2m    (req_ack_link_s2m)
    );

    receiver #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_receiver (
        .clk             (clk_b),
        .rst_n           (rst_n_receiver),
        .req_ack_in_m2s  (req_ack_link_m2s),
        .req_ack_in_s2m  (req_ack_link_s2m),
        .rx_out_m2s      (rx_out_m2s),
        .rx_out_s2m      (rx_out_s2m)
    );
endmodule
