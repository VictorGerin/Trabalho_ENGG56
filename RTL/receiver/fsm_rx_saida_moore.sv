`timescale 1ns / 1ps

module fsm_rx_saida_moore #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              rx_done,
    input  rx_out_s2m_t       rx_out_s2m,
    input  logic [ADDR_W:0]   count,
    input  logic [DATA_W-1:0] bram_rd_data,
    output logic              out_valid,
    output logic              out_done,
    output logic              dec,
    output logic [DATA_W-1:0] data_out
);
    typedef enum logic [1:0] {
        TX_IDLE  = 2'd0,
        TX_VALID = 2'd1,
        TX_DONE  = 2'd2
    } state_t;

    state_t state, next_state;

    assign dec = (state == TX_VALID) && rx_out_s2m.out_ready && (count > 0);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= TX_IDLE;
            data_out <= '0;
        end else begin
            state <= next_state;
            if ((state == TX_IDLE && rx_done && (count > 0)) ||
                (state == TX_VALID && dec && (count > 1))) begin
                data_out <= bram_rd_data;
            end
        end
    end

    always_comb begin
        next_state = state;
        case (state)
            TX_IDLE: begin
                if (rx_done && (count > 0))
                    next_state = TX_VALID;
            end
            TX_VALID: begin
                if (dec && (count == 1))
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
