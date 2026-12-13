`timescale 1ns / 1ps

module fsm_saida_moore #(
    parameter int ADDR_W = 4
)(
    input  logic            clk,
    input  logic            rst_n,
    input  logic            wr_done,
    output logic            out_req,
    input  logic            out_ack_sync,
    input  logic [ADDR_W:0] count,
    output logic            rd_en,
    output logic            load_data
);
    typedef enum logic [1:0] {
        RD_IDLE         = 2'd0,
        RD_REQ          = 2'd1,
        RD_WAIT_ACK_LOW = 2'd2
    } state_t;

    state_t state, next_state;

    // Saída de Moore: depende apenas do estado atual
    assign out_req = (state == RD_REQ);

    // Palavra aceita quando em requisição ativa com ACK sincronizado e fila não vazia
    assign rd_en   = (state == RD_REQ) && out_ack_sync && (count > 5'd0);

    always_comb begin
        next_state = state;
        load_data  = 1'b0;

        case (state)
            RD_IDLE: begin
                // Aguarda receber todas as 16 palavras (wr_done) antes de iniciar REQ/ACK
                if (wr_done && (count > 5'd0)) begin
                    next_state = RD_REQ;
                    load_data  = 1'b1;
                end
            end

            RD_REQ: begin
                if (rd_en) begin
                    next_state = RD_WAIT_ACK_LOW;
                end
            end

            RD_WAIT_ACK_LOW: begin
                if (!out_ack_sync) begin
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

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= RD_IDLE;
        else
            state <= next_state;
    end
endmodule
