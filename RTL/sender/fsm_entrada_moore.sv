`timescale 1ns / 1ps

module fsm_entrada_moore #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  valid_ready_m2s_t  valid_ready_in_m2s,
    output valid_ready_s2m_t  valid_ready_in_s2m,
    input  logic [ADDR_W:0]   next_count,
    output logic              inc,
    output logic              wr_en
);
    localparam int DEPTH = (1 << ADDR_W);

    typedef enum logic {
        WR_ACCEPT = 1'b0,
        WR_FULL   = 1'b1
    } state_t;

    state_t state, next_state;

    // Saída de Moore: depende apenas do estado atual
    assign valid_ready_in_s2m.ready = (state == WR_ACCEPT);

    // Sinais de controle da escrita (habilita quando aceitando e há dado válido)
    assign inc   = (state == WR_ACCEPT) && valid_ready_in_m2s.valid;
    assign wr_en = inc;

    always_comb begin
        next_state = state;
        case (state)
            WR_ACCEPT: begin
                if (inc && (next_count == DEPTH))
                    next_state = WR_FULL;
            end
            WR_FULL: begin
                if (next_count < DEPTH)
                    next_state = WR_ACCEPT;
            end
            default: next_state = WR_ACCEPT;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= WR_ACCEPT;
        else
            state <= next_state;
    end
endmodule
