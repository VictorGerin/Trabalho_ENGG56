`timescale 1ns / 1ps

module fsm_rx_saida_moore #(
    parameter int ADDR_W = 4
)(
    input  logic            clk,
    input  logic            rst_n,
    input  logic            rx_done,
    input  logic            out_ready,
    input  logic [ADDR_W:0] count,
    output logic            out_valid,
    output logic            out_done,
    output logic            rd_en,
    output logic            load_data
);
    typedef enum logic [1:0] {
        TX_IDLE  = 2'd0,
        TX_VALID = 2'd1,
        TX_DONE  = 2'd2
    } state_t;

    state_t state, next_state;

    assign rd_en     = (state == TX_VALID) && out_ready && (count > 0);
    assign load_data = (state == TX_IDLE && rx_done && (count > 0)) ||
                       (state == TX_VALID && rd_en && (count > 1));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= TX_IDLE;
        else
            state <= next_state;
    end

    always_comb begin
        next_state = state;
        case (state)
            TX_IDLE: begin
                if (rx_done && (count > 0))
                    next_state = TX_VALID;
            end
            TX_VALID: begin
                if (rd_en && (count == 1))
                    next_state = TX_DONE;
            end
            TX_DONE: begin
                next_state = TX_IDLE;
            end
            default: next_state = TX_IDLE;
        endcase
    end

    always_comb begin
        out_valid = (state == TX_VALID);
        out_done  = (state == TX_DONE);
    end
endmodule
