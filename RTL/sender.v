`timescale 1ns / 1ps

module sender #(
    parameter DATA_W = 16,
    parameter DEPTH  = 16,
    parameter ADDR_W = 4
)(
    input  wire              clk,
    input  wire              rst_n,

    // Entrada VALID / READY
    input  wire              in_valid,
    output wire              in_ready,
    input  wire [DATA_W-1:0] in_data,

    // Saída REQ / ACK
    output wire              out_req,
    input  wire              out_ack,
    output wire [DATA_W-1:0] out_data
);
    // Memória BRAM interna (16 palavras de 16 bits)
    reg [DATA_W-1:0] bram [0:DEPTH-1];

    reg [ADDR_W-1:0] wr_ptr;
    reg [ADDR_W-1:0] rd_ptr;
    reg [ADDR_W:0]   count;

    wire            inc;
    wire            dec;
    wire            wr_en;
    wire            rd_en;
    reg  [ADDR_W:0] next_count;

    // Sincronizador de 2 estágios para out_ack
    reg             out_ack_ff1;
    reg             out_ack_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_ack_ff1  <= 1'b0;
            out_ack_sync <= 1'b0;
        end else begin
            out_ack_ff1  <= out_ack;
            out_ack_sync <= out_ack_ff1;
        end
    end

    // Endereço efetivo de leitura para pré-buscar o próximo dado quando dec == 1
    wire [ADDR_W-1:0] eff_rd_addr = dec ? (rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1}) : rd_ptr;
    wire [DATA_W-1:0] bram_rd_data = bram[eff_rd_addr];

    // Circuito combinacional de atualização de count (+1 / -1 / manter)
    always @(*) begin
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
        .in_valid   (in_valid),
        .next_count (next_count),
        .in_ready   (in_ready),
        .inc        (inc),
        .wr_en      (wr_en)
    );

    fsm_saida_moore #(
        .DATA_W(DATA_W),
        .ADDR_W(ADDR_W)
    ) u_fsm_out (
        .clk          (clk),
        .rst_n        (rst_n),
        .out_ack      (out_ack_sync),
        .count        (count),
        .next_count   (next_count),
        .bram_rd_data (bram_rd_data),
        .out_req      (out_req),
        .dec          (dec),
        .rd_en        (rd_en),
        .out_data     (out_data)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= {ADDR_W{1'b0}};
            rd_ptr <= {ADDR_W{1'b0}};
            count  <= {(ADDR_W+1){1'b0}};
        end else begin
            count <= next_count;

            if (wr_en) begin
                bram[wr_ptr] <= in_data;
                wr_ptr       <= wr_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end

            if (dec) begin
                rd_ptr <= rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            end
        end
    end
endmodule

