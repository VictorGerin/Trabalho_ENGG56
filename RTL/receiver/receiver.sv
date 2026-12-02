`timescale 1ns / 1ps

module receiver #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,

    // Entrada REQ / ACK (vindo do sender)
    input  logic              in_req,
    input  logic [DATA_W-1:0] in_data,
    output logic              in_ack,

    // Saída VALID / READY + controle
    output logic              rx_done,
    output logic [DATA_W-1:0] data_out,
    output logic              out_valid,
    input  logic              out_ready,
    output logic              out_done
);
    // Memória BRAM interna (16 palavras de 16 bits)
    logic [DATA_W-1:0] bram [0:DEPTH-1];

    logic [ADDR_W-1:0] wr_ptr;
    logic [ADDR_W-1:0] rd_ptr;
    logic [ADDR_W:0]   count;

    logic wr_en;
    logic rd_en;

    // Sincronizador de 2 estágios para in_req
    logic in_req_ff1;
    logic in_req_sync;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_req_ff1  <= 1'b0;
            in_req_sync <= 1'b0;
        end else begin
            in_req_ff1  <= in_req;
            in_req_sync <= in_req_ff1;
        end
    end

    // Endereço efetivo de leitura para pré-buscar o próximo dado quando rd_en == 1
    logic [ADDR_W-1:0] eff_rd_addr;
    logic [DATA_W-1:0] bram_rd_data;

    assign eff_rd_addr  = rd_en ? (rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1}) : rd_ptr;
    assign bram_rd_data = bram[eff_rd_addr];

    fsm_rx_entrada_moore #(
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_fsm_rx_in (
        .clk         (clk),
        .rst_n       (rst_n),
        .in_req_sync (in_req_sync),
        .in_ack      (in_ack),
        .count       (count),
        .wr_en       (wr_en),
        .rx_done     (rx_done)
    );

    fsm_rx_saida_moore #(
        .DATA_W(DATA_W),
        .ADDR_W(ADDR_W)
    ) u_fsm_rx_out (
        .clk          (clk),
        .rst_n        (rst_n),
        .rx_done      (rx_done),
        .out_ready    (out_ready),
        .count        (count),
        .bram_rd_data (bram_rd_data),
        .out_valid    (out_valid),
        .out_done     (out_done),
        .rd_en          (rd_en),
        .data_out     (data_out)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count  <= '0;
        end else begin
            if (wr_en && !rd_en)
                count <= count + 5'd1;
            else if (!wr_en && rd_en)
                count <= count - 5'd1;

            if (wr_en) begin
                bram[wr_ptr] <= in_data;
                wr_ptr       <= wr_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end

            if (rd_en) begin
                rd_ptr <= rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end
        end
    end
endmodule
