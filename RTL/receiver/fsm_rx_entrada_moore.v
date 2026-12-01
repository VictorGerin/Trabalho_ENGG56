`timescale 1ns / 1ps

module fsm_rx_entrada_moore #(
    parameter DEPTH  = 16,
    parameter ADDR_W = 4
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire              in_req_sync,
    input  wire [ADDR_W:0]   count,
    input  wire              out_done,
    output reg               in_ack,
    output reg               wr_en,
    output reg               rx_done
);
    localparam [1:0] RX_WAIT_REQ = 2'd0,
                     RX_WRITE    = 2'd1,
                     RX_ACK      = 2'd2,
                     RX_DONE_ST  = 2'd3;

    reg [1:0] state, next_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= RX_WAIT_REQ;
        else
            state <= next_state;
    end

    always @(*) begin
        next_state = state;
        case (state)
            RX_WAIT_REQ: begin
                if (in_req_sync && (count < DEPTH))
                    next_state = RX_WRITE;
            end
            RX_WRITE: begin
                next_state = RX_ACK;
            end
            RX_ACK: begin
                if (!in_req_sync) begin
                    if (count == DEPTH)
                        next_state = RX_DONE_ST;
                    else
                        next_state = RX_WAIT_REQ;
                end
            end
            RX_DONE_ST: begin
                if (out_done)
                    next_state = RX_WAIT_REQ;
            end
            default: next_state = RX_WAIT_REQ;
        endcase
    end

    always @(*) begin
        in_ack  = (state == RX_ACK);
        wr_en   = (state == RX_WRITE);
        rx_done = (state == RX_DONE_ST);
    end
endmodule
