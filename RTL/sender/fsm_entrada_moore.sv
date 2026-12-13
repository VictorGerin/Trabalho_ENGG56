`timescale 1ns / 1ps

// FSM de entrada do Sender (VALID / READY - domínio clk_a) — 100% Moore
// Reset -> WR_IDLE (in_ready = 0) -> WR_ACCEPT (in_ready = 1).
// Aceita exatamente DEPTH (16) palavras por ciclo de reset. Após a 16ª palavra
// aceita, vai para WR_DONE, mantém in_ready = 0 e ativa wr_done = 1 até o próximo reset.
module fsm_entrada_moore #(
    parameter int ADDR_W = 4
)(
    input  logic clk,
    input  logic rst_n,
    input  logic in_valid,
    output logic in_ready,
    output logic wr_done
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

    // Saídas de Moore puras: dependem apenas do estado atual
    assign in_ready = (state == WR_ACCEPT);
    assign wr_done  = (state == WR_DONE);

    // Handshake interno apenas para lógica de próximo estado e wr_total
    logic accept;
    assign accept = in_ready && in_valid;

    always_comb begin
        next_state = state;
        case (state)
            WR_IDLE: begin
                next_state = WR_ACCEPT; // 1 ciclo após o reset
            end
            WR_ACCEPT: begin
                if (accept && (wr_total == DEPTH - 1))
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
            if (accept)
                wr_total <= wr_total + 1'b1;
        end
    end
endmodule
