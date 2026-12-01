`timescale 1ns / 1ps

module receiver #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic         clk,
    input  logic         rst_n,

    // Barramento de entrada REQ / ACK (vindo do sender)
    input  req_ack_m2s_t req_ack_in_m2s,
    output req_ack_s2m_t req_ack_in_s2m,

    // Barramento de saída VALID / READY + controle
    output rx_out_m2s_t  rx_out_m2s,
    input  rx_out_s2m_t  rx_out_s2m
);
    // Memória BRAM interna (16 palavras de 16 bits)
    logic [DATA_W-1:0] bram [0:DEPTH-1];

    logic [ADDR_W-1:0] wr_ptr;
    logic [ADDR_W-1:0] rd_ptr;
    logic [ADDR_W:0]   count;

    logic wr_en;
    logic dec;

    // Sincronizador de 2 estágios para req_ack_in_m2s.req
    logic         in_req_ff1;
    req_ack_m2s_t req_ack_in_m2s_sync;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_req_ff1       <= 1'b0;
            req_ack_in_m2s_sync.req  <= 1'b0;
            req_ack_in_m2s_sync.data <= '0;
        end else begin
            in_req_ff1       <= req_ack_in_m2s.req;
            req_ack_in_m2s_sync.req  <= in_req_ff1;
            req_ack_in_m2s_sync.data <= req_ack_in_m2s.data;
        end
    end

    // Endereço efetivo de leitura para pré-buscar o próximo dado quando dec == 1
    logic [ADDR_W-1:0] eff_rd_addr;
    logic [DATA_W-1:0] bram_rd_data;

    assign eff_rd_addr  = dec ? (rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1}) : rd_ptr;
    assign bram_rd_data = bram[eff_rd_addr];

    fsm_rx_entrada_moore #(
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_fsm_rx_in (
        .clk         (clk),
        .rst_n       (rst_n),
        .req_ack_in_m2s_sync (req_ack_in_m2s_sync),
        .req_ack_in_s2m      (req_ack_in_s2m),
        .count       (count),
        .out_done    (rx_out_m2s.out_done),
        .wr_en       (wr_en),
        .rx_done     (rx_out_m2s.rx_done)
    );

    fsm_rx_saida_moore #(
        .DATA_W(DATA_W),
        .ADDR_W(ADDR_W)
    ) u_fsm_rx_out (
        .clk          (clk),
        .rst_n        (rst_n),
        .rx_done      (rx_out_m2s.rx_done),
        .rx_out_s2m      (rx_out_s2m),
        .count        (count),
        .bram_rd_data (bram_rd_data),
        .out_valid    (rx_out_m2s.out_valid),
        .out_done     (rx_out_m2s.out_done),
        .dec          (dec),
        .data_out     (rx_out_m2s.data_out)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count  <= '0;
        end else begin
            if (wr_en && !dec)
                count <= count + 5'd1;
            else if (!wr_en && dec)
                count <= count - 5'd1;

            if (wr_en) begin
                bram[wr_ptr] <= req_ack_in_m2s.data;
                wr_ptr       <= wr_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end

            if (dec) begin
                rd_ptr <= rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end
        end
    end
endmodule
