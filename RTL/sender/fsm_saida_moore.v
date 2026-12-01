`timescale 1ns / 1ps

module fsm_saida_moore #(
    parameter DATA_W = 16,
    parameter ADDR_W = 4
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire              out_ack,
    input  wire [ADDR_W:0]   count,
    input  wire [ADDR_W:0]   next_count,
    input  wire [DATA_W-1:0] bram_rd_data,
    output wire              out_req,
    output wire              dec,
    output wire              rd_en,
    output reg  [DATA_W-1:0] out_data
);
    localparam [1:0] RD_IDLE         = 2'd0;
    localparam [1:0] RD_REQ          = 2'd1;
    localparam [1:0] RD_WAIT_ACK_LOW = 2'd2;

    reg [1:0] state, next_state;
    reg load_data;

    // Saída de Moore: depende apenas do estado atual
    assign out_req = (state == RD_REQ);

    // Palavra aceita quando em requisição ativa com ACK e fila não vazia
    assign dec   = (state == RD_REQ) && out_ack && (count > 5'd0);
    assign rd_en = load_data;

    always @(*) begin
        next_state = state;
        load_data  = 1'b0;

        case (state)
            RD_IDLE: begin
                if (count > 5'd0) begin
                    next_state = RD_REQ;
                    load_data  = 1'b1;
                end
            end

            RD_REQ: begin
                if (dec) begin
                    next_state = RD_WAIT_ACK_LOW;
                end
            end

            RD_WAIT_ACK_LOW: begin
                if (!out_ack) begin
                    if (count > 5'd0) begin
                        next_state = RD_REQ;
                        load_data  = 1'b1;
                    end else begin
                        next_state = RD_IDLE;
                    end
                end
            end

            default: next_state = RD_IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= RD_IDLE;
            out_data <= {DATA_W{1'b0}};
        end else begin
            state <= next_state;
            if (load_data)
                out_data <= bram_rd_data;
        end
    end
endmodule
