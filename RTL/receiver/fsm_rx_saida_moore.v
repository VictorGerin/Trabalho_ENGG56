`timescale 1ns / 1ps

module fsm_rx_saida_moore #(
    parameter DATA_W = 16,
    parameter ADDR_W = 4
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire              rx_done,
    input  wire              out_ready,
    input  wire [ADDR_W:0]   count,
    input  wire [DATA_W-1:0] bram_rd_data,
    output reg               out_valid,
    output reg               out_done,
    output wire              dec,
    output reg  [DATA_W-1:0] data_out
);
    localparam [1:0] TX_IDLE  = 2'd0,
                     TX_VALID = 2'd1,
                     TX_DONE  = 2'd2;

    reg [1:0] state, next_state;

    assign dec = (state == TX_VALID) && out_ready && (count > 0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= TX_IDLE;
            data_out <= {DATA_W{1'b0}};
        end else begin
            state <= next_state;
            if ((state == TX_IDLE && rx_done && (count > 0)) ||
                (state == TX_VALID && dec && (count > 1))) begin
                data_out <= bram_rd_data;
            end
        end
    end

    always @(*) begin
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

    always @(*) begin
        out_valid = (state == TX_VALID);
        out_done  = (state == TX_DONE);
    end
endmodule
