`timescale 1ns / 1ps

module receiver #(
    parameter DATA_W = 16,
    parameter DEPTH  = 16,
    parameter ADDR_W = 4
)(
    input  wire              clk,
    input  wire              rst_n,

    // Entrada REQ / ACK (vinda do sender)
    input  wire              in_req,
    output wire              in_ack,
    input  wire [DATA_W-1:0] in_data,

    // Saída VALID / READY + sinais de controle
    output wire              rx_done,
    input  wire              out_ready,
    output wire [DATA_W-1:0] data_out,
    output wire              out_valid,
    output wire              out_done
);
    // Memória BRAM interna (16 palavras de 16 bits)
    reg [DATA_W-1:0] bram [0:DEPTH-1];

    reg [ADDR_W-1:0] wr_ptr;
    reg [ADDR_W-1:0] rd_ptr;
    reg [ADDR_W:0]   count;

    wire wr_en;
    wire dec;

    // Sincronizador de 2 estágios para in_req
    reg in_req_ff1;
    reg in_req_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_req_ff1  <= 1'b0;
            in_req_sync <= 1'b0;
        end else begin
            in_req_ff1  <= in_req;
            in_req_sync <= in_req_ff1;
        end
    end

    // Endereço efetivo de leitura para pré-buscar o próximo dado quando dec == 1
    wire [ADDR_W-1:0] eff_rd_addr = dec ? (rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1}) : rd_ptr;
    wire [DATA_W-1:0] bram_rd_data = bram[eff_rd_addr];

    fsm_rx_entrada_moore #(
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_fsm_rx_in (
        .clk         (clk),
        .rst_n       (rst_n),
        .in_req_sync (in_req_sync),
        .count       (count),
        .out_done    (out_done),
        .in_ack      (in_ack),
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
        .dec          (dec),
        .data_out     (data_out)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= {ADDR_W{1'b0}};
            rd_ptr <= {ADDR_W{1'b0}};
            count  <= {(ADDR_W+1){1'b0}};
        end else begin
            if (wr_en && !dec)
                count <= count + 5'd1;
            else if (!wr_en && dec)
                count <= count - 5'd1;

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
