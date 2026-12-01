`timescale 1ns / 1ps

module fsm_entrada_moore #(
    parameter ADDR_W = 4
)(
    input  wire            clk,
    input  wire            rst_n,
    input  wire            in_valid,
    input  wire [ADDR_W:0] next_count,
    output wire            in_ready,
    output wire            inc,
    output wire            wr_en
);
    localparam WR_ACCEPT = 1'b0;
    localparam WR_FULL   = 1'b1;

    reg state, next_state;

    // Saída de Moore: depende apenas do estado atual
    assign in_ready = (state == WR_ACCEPT);

    // Aceita palavra quando pronto, com dado válido e sem estourar 16 palavras
    assign inc   = (state == WR_ACCEPT) && in_valid && (next_count <= 5'd16);
    assign wr_en = inc;

    always @(*) begin
        next_state = state;
        case (state)
            WR_ACCEPT: begin
                if (inc && (next_count == 5'd16))
                    next_state = WR_FULL;
            end
            WR_FULL: begin
                if (next_count < 5'd16)
                    next_state = WR_ACCEPT;
            end
            default: next_state = WR_ACCEPT;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= WR_ACCEPT;
        else
            state <= next_state;
    end
endmodule
