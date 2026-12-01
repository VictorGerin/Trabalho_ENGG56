`timescale 1ns / 1ps

// FSM de entrada do Sender (VALID / READY - domínio clk_a)
// Reset -> WR_IDLE (ready = 0, nada é aceito durante o reset) -> WR_ACCEPT.
// Aceita exatamente DEPTH (16) palavras por ciclo de reset. Após a 16ª palavra
// aceita, vai para WR_DONE e mantém ready = 0 até o próximo reset.
module fsm_entrada_moore #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  valid_ready_m2s_t  valid_ready_in_m2s,
    output valid_ready_s2m_t  valid_ready_in_s2m,
    input  logic [ADDR_W:0]   next_count, // mantido por compatibilidade (não usado)
    output logic              inc,
    output logic              wr_en
);
    localparam int DEPTH = (1 << ADDR_W);

    typedef enum logic [1:0] {
        WR_IDLE   = 2'd0,
        WR_ACCEPT = 2'd1,
        WR_DONE   = 2'd2
    } state_t;

    state_t state, next_state;

    // Contador de palavras aceitas no bloco atual (0..DEPTH)
    logic [ADDR_W:0] wr_total;

    // Saída de Moore: depende apenas do estado atual
    assign valid_ready_in_s2m.ready = (state == WR_ACCEPT);

    // Sinais de controle da escrita (habilita quando aceitando e há dado válido)
    assign inc   = (state == WR_ACCEPT) && valid_ready_in_m2s.valid;
    assign wr_en = inc;

    always_comb begin
        next_state = state;
        case (state)
            WR_IDLE: begin
                next_state = WR_ACCEPT; // 1 ciclo após o reset
            end
            WR_ACCEPT: begin
                if (inc && (wr_total == DEPTH - 1))
                    next_state = WR_DONE;
            end
            WR_DONE: begin
                next_state = WR_DONE; // bloco completo: aguarda reset
            end
            default: next_state = WR_IDLE;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= WR_IDLE;
            wr_total <= '0;
        end else begin
            state <= next_state;
            if (inc)
                wr_total <= wr_total + 1'b1;
        end
    end
endmodule
