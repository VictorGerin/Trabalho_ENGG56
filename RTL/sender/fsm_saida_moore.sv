`timescale 1ns / 1ps

module fsm_saida_moore #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    output req_ack_m2s_t      req_ack_out_m2s,
    input  req_ack_s2m_t      req_ack_out_s2m_sync,
    input  logic [ADDR_W:0]   count,
    input  logic [ADDR_W:0]   next_count,
    input  logic [DATA_W-1:0] bram_rd_data,
    output logic              dec,
    output logic              rd_en
);
    typedef enum logic [1:0] {
        RD_IDLE         = 2'd0,
        RD_REQ          = 2'd1,
        RD_WAIT_ACK_LOW = 2'd2
    } state_t;

    state_t state, next_state;
    logic   load_data;
    logic [DATA_W-1:0] out_data_reg;

    // Saída de Moore: depende apenas do estado atual
    assign req_ack_out_m2s.req  = (state == RD_REQ);
    assign req_ack_out_m2s.data = out_data_reg;

    // Palavra aceita quando em requisição ativa com ACK sincronizado e fila não vazia
    assign dec   = (state == RD_REQ) && req_ack_out_s2m_sync.ack && (count > 5'd0);
    assign rd_en = load_data;

    always_comb begin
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
                if (!req_ack_out_s2m_sync.ack) begin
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
        if (!rst_n) begin
            state        <= RD_IDLE;
            out_data_reg <= '0;
        end else begin
            state <= next_state;
            if (load_data) begin
                out_data_reg <= bram_rd_data;
            end
        end
    end
endmodule
