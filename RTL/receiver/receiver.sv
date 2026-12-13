`timescale 1ns / 1ps

module receiver #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              rst_n_dp,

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
    logic              load_data;
    logic [ADDR_W:0]   next_count;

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
        .ADDR_W(ADDR_W)
    ) u_fsm_rx_out (
        .clk       (clk),
        .rst_n     (rst_n),
        .rx_done   (rx_done),
        .out_ready (out_ready),
        .count     (count),
        .out_valid (out_valid),
        .out_done  (out_done),
        .rd_en     (rd_en),
        .load_data (load_data)
    );

    always_ff @(posedge clk or negedge rst_n_dp) begin
        if (!rst_n_dp) begin
            wr_ptr   <= '0;
            rd_ptr   <= '0;
            count    <= '0;
            data_out <= '0;
        end else begin
            count <= next_count;

            if (wr_en) begin
                bram[wr_ptr] <= in_data;
                wr_ptr       <= wr_ptr + 1'b1;
            end

            if (rd_en) begin
                rd_ptr <= rd_ptr + 1'b1;
            end

            if (load_data) begin
                data_out <= bram_rd_data;
            end
        end
    end
endmodule
