`timescale 1ns / 1ps

module sender #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              rst_n_dp,

    // Entrada (VALID / READY)
    input  logic              in_valid,
    input  logic [DATA_W-1:0] data_in,
    output logic              in_ready,

    // Saída (REQ / ACK)
    output logic              out_req,
    output logic [DATA_W-1:0] out_data,
    input  logic              out_ack
);
    // Memória BRAM interna (16 palavras de 16 bits)
    logic [DATA_W-1:0] bram [0:DEPTH-1];

    logic [ADDR_W-1:0] wr_ptr;
    logic [ADDR_W-1:0] rd_ptr;
    logic [ADDR_W:0]   count;

    logic              rd_en;
    logic              wr_en;
    logic              wr_done;
    logic              load_data;
    logic [ADDR_W:0]   next_count;

    // Sincronizador de 2 estágios para out_ack
    logic              out_ack_ff1;
    logic              out_ack_sync;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_ack_ff1  <= 1'b0;
            out_ack_sync <= 1'b0;
        end else begin
            out_ack_ff1  <= out_ack;
            out_ack_sync <= out_ack_ff1;
        end
    end

    // Endereço efetivo de leitura para pré-buscar o próximo dado quando rd_en == 1
    logic [ADDR_W-1:0] eff_rd_addr;
    logic [DATA_W-1:0] bram_rd_data;

    assign eff_rd_addr  = rd_en ? (rd_ptr + 1'b1) : rd_ptr;
    assign bram_rd_data = bram[eff_rd_addr];

    // Circuito combinacional de atualização de count (+1 / -1 / manter)
    always_comb begin
        case ({wr_en, rd_en})
            2'b10:   next_count = (count < DEPTH) ? (count + 5'd1) : count;
            2'b01:   next_count = (count > 5'd0)  ? (count - 5'd1) : count;
            default: next_count = count; // 2'b00 ou 2'b11
        endcase
    end

    assign wr_en = in_ready && in_valid;

    fsm_entrada_moore #(
        .ADDR_W(ADDR_W)
    ) u_fsm_in (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (in_valid),
        .in_ready (in_ready),
        .wr_done  (wr_done)
    );

    fsm_saida_moore #(
        .ADDR_W(ADDR_W)
    ) u_fsm_out (
        .clk          (clk),
        .rst_n        (rst_n),
        .wr_done      (wr_done),
        .out_req      (out_req),
        .out_ack_sync (out_ack_sync),
        .count        (count),
        .rd_en        (rd_en),
        .load_data    (load_data)
    );

    always_ff @(posedge clk or negedge rst_n_dp) begin
        if (!rst_n_dp) begin
            wr_ptr   <= '0;
            rd_ptr   <= '0;
            count    <= '0;
            out_data <= '0;
        end else begin
            count <= next_count;

            if (wr_en) begin
                bram[wr_ptr] <= data_in;
                wr_ptr       <= wr_ptr + 1'b1;
            end

            if (rd_en) begin
                rd_ptr <= rd_ptr + 1'b1;
            end

            if (load_data) begin
                out_data <= bram_rd_data;
            end
        end
    end
endmodule
