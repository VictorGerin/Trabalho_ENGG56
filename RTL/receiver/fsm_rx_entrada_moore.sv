`timescale 1ns / 1ps

module fsm_rx_entrada_moore #(
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  req_ack_m2s_t      req_ack_in_m2s_sync,
    output req_ack_s2m_t      req_ack_in_s2m,
    input  logic [ADDR_W:0]   count,
    input  logic              out_done,
    output logic              wr_en,
    output logic              rx_done
);
    typedef enum logic [1:0] {
        RX_WAIT_REQ = 2'd0,
        RX_WRITE    = 2'd1,
        RX_ACK      = 2'd2,
        RX_DONE_ST  = 2'd3
    } state_t;

    state_t state, next_state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= RX_WAIT_REQ;
        else
            state <= next_state;
    end

    always_comb begin
        next_state = state;
        case (state)
            RX_WAIT_REQ: begin
                if (req_ack_in_m2s_sync.req && (count < DEPTH))
                    next_state = RX_WRITE;
            end
            RX_WRITE: begin
                next_state = RX_ACK;
            end
            RX_ACK: begin
                if (!req_ack_in_m2s_sync.req) begin
                    if (count == DEPTH)
                        next_state = RX_DONE_ST;
                    else
                        next_state = RX_WAIT_REQ;
                end
            end
            RX_DONE_ST: begin
                // RX_DONE permanece ativo até o reset (especificação 3.4)
                next_state = RX_DONE_ST;
            end
            default: next_state = RX_WAIT_REQ;
        endcase
    end

    always_comb begin
        req_ack_in_s2m.ack = (state == RX_ACK);
        wr_en      = (state == RX_WRITE);
        rx_done    = (state == RX_DONE_ST);
    end
endmodule
