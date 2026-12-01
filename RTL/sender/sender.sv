`timescale 1ns / 1ps

module sender #(
    parameter int DATA_W = 16,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic             clk,
    input  logic             rst_n,

    // Barramento de entrada (VALID / READY)
    input  valid_ready_m2s_t valid_ready_in_m2s,
    output valid_ready_s2m_t valid_ready_in_s2m,

    // Barramento de saída (REQ / ACK)
    output req_ack_m2s_t     req_ack_out_m2s,
    input  req_ack_s2m_t     req_ack_out_s2m
);
    // Memória BRAM interna (16 palavras de 16 bits)
    logic [DATA_W-1:0] bram [0:DEPTH-1];

    logic [ADDR_W-1:0] wr_ptr;
    logic [ADDR_W-1:0] rd_ptr;
    logic [ADDR_W:0]   count;

    logic              inc;
    logic              dec;
    logic              wr_en;
    logic              rd_en;
    logic [ADDR_W:0]   next_count;

    // Sincronizador de 2 estágios para req_ack_out_s2m.ack
    logic              out_ack_ff1;
    req_ack_s2m_t      req_ack_out_s2m_sync;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_ack_ff1      <= 1'b0;
            req_ack_out_s2m_sync.ack <= 1'b0;
        end else begin
            out_ack_ff1      <= req_ack_out_s2m.ack;
            req_ack_out_s2m_sync.ack <= out_ack_ff1;
        end
    end

    // Endereço efetivo de leitura para pré-buscar o próximo dado quando dec == 1
    logic [ADDR_W-1:0] eff_rd_addr;
    logic [DATA_W-1:0] bram_rd_data;

    assign eff_rd_addr  = dec ? (rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1}) : rd_ptr;
    assign bram_rd_data = bram[eff_rd_addr];

    // Circuito combinacional de atualização de count (+1 / -1 / manter)
    always_comb begin
        case ({inc, dec})
            2'b10:   next_count = (count < DEPTH) ? (count + 5'd1) : count;
            2'b01:   next_count = (count > 5'd0)  ? (count - 5'd1) : count;
            default: next_count = count; // 2'b00 ou 2'b11
        endcase
    end

    fsm_entrada_moore #(
        .ADDR_W(ADDR_W)
    ) u_fsm_in (
        .clk        (clk),
        .rst_n      (rst_n),
        .valid_ready_in_m2s     (valid_ready_in_m2s),
        .valid_ready_in_s2m     (valid_ready_in_s2m),
        .next_count (next_count),
        .inc        (inc),
        .wr_en      (wr_en)
    );

    fsm_saida_moore #(
        .DATA_W(DATA_W),
        .ADDR_W(ADDR_W)
    ) u_fsm_out (
        .clk          (clk),
        .rst_n        (rst_n),
        .req_ack_out_m2s      (req_ack_out_m2s),
        .req_ack_out_s2m_sync (req_ack_out_s2m_sync),
        .count        (count),
        .next_count   (next_count),
        .bram_rd_data (bram_rd_data),
        .dec          (dec),
        .rd_en        (rd_en)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count  <= '0;
        end else begin
            count <= next_count;

            if (wr_en) begin
                bram[wr_ptr] <= valid_ready_in_m2s.data;
                wr_ptr       <= wr_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end

            if (dec) begin
                rd_ptr <= rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end
        end
    end
endmodule
