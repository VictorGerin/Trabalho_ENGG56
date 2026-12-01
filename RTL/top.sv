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
    // Portas planas (nomes da especificação) -> barramentos internos (structs)
    logic             clk_a, clk_b, rst_n;
    valid_ready_m2s_t valid_ready_in_m2s;
    valid_ready_s2m_t valid_ready_in_s2m;
    rx_out_m2s_t      rx_out_m2s;
    rx_out_s2m_t      rx_out_s2m;

    assign clk_a = CLK_A;
    assign clk_b = CLK_B;
    assign rst_n = RST_N;

    assign valid_ready_in_m2s.valid = IN_VALID;
    assign valid_ready_in_m2s.data  = DATA_IN;
    assign IN_READY                 = valid_ready_in_s2m.ready;

    assign RX_DONE              = rx_out_m2s.rx_done;
    assign DATA_OUT             = rx_out_m2s.data_out;
    assign OUT_VALID            = rx_out_m2s.out_valid;
    assign OUT_DONE             = rx_out_m2s.out_done;
    assign rx_out_s2m.out_ready = OUT_READY;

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
