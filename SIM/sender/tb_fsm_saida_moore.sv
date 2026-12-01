`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: gera transações de estímulo para o Driver
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    output logic              tx_valid,
    output logic              tx_out_ack,
    output logic [ADDR_W:0]   tx_count,
    output logic [ADDR_W:0]   tx_next_count,
    output logic [DATA_W-1:0] tx_bram_rd_data,
    output logic              done
);
    int step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step            <= 0;
            tx_valid        <= 1'b0;
            tx_out_ack      <= 1'b0;
            tx_count        <= '0;
            tx_next_count   <= '0;
            tx_bram_rd_data <= '0;
            done            <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            case (step)
                // Idle com fila vazia (count == 0)
                0: begin tx_out_ack <= 1'b0; tx_count <= 5'd0; tx_next_count <= 5'd0; tx_bram_rd_data <= 16'h0000; end
                // RD_IDLE -> RD_REQ (count > 0), carrega 0xAAAA
                1: begin tx_out_ack <= 1'b0; tx_count <= 5'd2; tx_next_count <= 5'd2; tx_bram_rd_data <= 16'hAAAA; end
                // RD_REQ sem ACK -> mantém req e dado
                2: begin tx_out_ack <= 1'b0; tx_count <= 5'd2; tx_next_count <= 5'd2; tx_bram_rd_data <= 16'hBBBB; end
                // RD_REQ com ACK -> dec=1, vai para RD_WAIT_ACK_LOW
                3: begin tx_out_ack <= 1'b1; tx_count <= 5'd2; tx_next_count <= 5'd2; tx_bram_rd_data <= 16'hBBBB; end
                // RD_WAIT_ACK_LOW com ACK ainda alto -> permanece
                4: begin tx_out_ack <= 1'b1; tx_count <= 5'd1; tx_next_count <= 5'd1; tx_bram_rd_data <= 16'hBBBB; end
                // ACK baixa e count > 0 -> RD_REQ, carrega 0xBBBB
                5: begin tx_out_ack <= 1'b0; tx_count <= 5'd1; tx_next_count <= 5'd1; tx_bram_rd_data <= 16'hBBBB; end
                // RD_REQ com ACK -> dec=1, RD_WAIT_ACK_LOW
                6: begin tx_out_ack <= 1'b1; tx_count <= 5'd1; tx_next_count <= 5'd1; tx_bram_rd_data <= 16'hCCCC; end
                // ACK baixa e count == 0 -> RD_IDLE
                7: begin tx_out_ack <= 1'b0; tx_count <= 5'd0; tx_next_count <= 5'd0; tx_bram_rd_data <= 16'hCCCC; end
                // RD_IDLE com fila vazia -> permanece
                8: begin tx_out_ack <= 1'b0; tx_count <= 5'd0; tx_next_count <= 5'd0; tx_bram_rd_data <= 16'hDDDD; end
                default: begin
                    tx_valid <= 1'b0;
                    done     <= 1'b1;
                end
            endcase
            step <= step + 1;
        end else if (done) begin
            tx_valid <= 1'b0;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: converte transações do Generator em sinais de entrada do duv
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic              tx_out_ack,
    input  logic [ADDR_W:0]   tx_count,
    input  logic [ADDR_W:0]   tx_next_count,
    input  logic [DATA_W-1:0] tx_bram_rd_data,
    output logic              drv_ready,
    output logic              out_ack,
    output logic [ADDR_W:0]   count,
    output logic [ADDR_W:0]   next_count,
    output logic [DATA_W-1:0] bram_rd_data
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_ack      <= 1'b0;
            count        <= '0;
            next_count   <= '0;
            bram_rd_data <= '0;
        end else if (tx_valid) begin
            out_ack      <= tx_out_ack;
            count        <= tx_count;
            next_count   <= tx_next_count;
            bram_rd_data <= tx_bram_rd_data;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os pinos do duv e repassa ao Checker
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              out_ack,
    input  logic [ADDR_W:0]   count,
    input  logic [ADDR_W:0]   next_count,
    input  logic [DATA_W-1:0] bram_rd_data,
    input  logic              out_req,
    input  logic              dec,
    input  logic              rd_en,
    input  logic [DATA_W-1:0] out_data,
    output logic              mon_valid,
    output logic              mon_out_ack,
    output logic [ADDR_W:0]   mon_count,
    output logic [ADDR_W:0]   mon_next_count,
    output logic [DATA_W-1:0] mon_bram_rd_data,
    output logic              mon_out_req,
    output logic              mon_dec,
    output logic              mon_rd_en,
    output logic [DATA_W-1:0] mon_out_data
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mon_valid        <= 1'b0;
            mon_out_ack      <= 1'b0;
            mon_count        <= '0;
            mon_next_count   <= '0;
            mon_bram_rd_data <= '0;
            mon_out_req      <= 1'b0;
            mon_dec          <= 1'b0;
            mon_rd_en        <= 1'b0;
            mon_out_data     <= '0;
        end else begin
            mon_valid        <= 1'b1;
            mon_out_ack      <= out_ack;
            mon_count        <= count;
            mon_next_count   <= next_count;
            mon_bram_rd_data <= bram_rd_data;
            mon_out_req      <= out_req;
            mon_dec          <= dec;
            mon_rd_en        <= rd_en;
            mon_out_data     <= out_data;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER (Scoreboard): obtém sinais do padrão ouro via VPI e compara com duv
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              mon_valid,
    input  logic              mon_out_ack,
    input  logic [ADDR_W:0]   mon_count,
    input  logic [ADDR_W:0]   mon_next_count,
    input  logic [DATA_W-1:0] mon_bram_rd_data,
    input  logic              mon_out_req,
    input  logic              mon_dec,
    input  logic              mon_rd_en,
    input  logic [DATA_W-1:0] mon_out_data,
    output int                pass_count,
    output int                fail_count
);
    int exp_out_req;
    int exp_dec;
    int exp_rd_en;
    int exp_out_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pass_count = 0;
            fail_count = 0;
            $golden_saida(0, 0, 0, 0, 0, exp_out_req, exp_dec, exp_rd_en, exp_out_data);
        end else if (mon_valid) begin
            $golden_saida(1, mon_out_ack, mon_count, mon_next_count, mon_bram_rd_data,
                          exp_out_req, exp_dec, exp_rd_en, exp_out_data);
            if (mon_out_req  === exp_out_req[0] &&
                mon_dec      === exp_dec[0] &&
                mon_rd_en    === exp_rd_en[0] &&
                mon_out_data === exp_out_data[DATA_W-1:0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] t=%0t ack=%0b cnt=%0d ncnt=%0d | duv(req=%0b dec=%0b rd=%0b data=%h) EXP(req=%0b dec=%0b rd=%0b data=%h)",
                         $time, mon_out_ack, mon_count, mon_next_count,
                         mon_out_req, mon_dec, mon_rd_en, mon_out_data,
                         exp_out_req[0], exp_dec[0], exp_rd_en[0], exp_out_data[DATA_W-1:0]);
            end
        end
    end
endmodule

// -----------------------------------------------------------------------------
// TOP DO TESTBENCH
// -----------------------------------------------------------------------------
module tb_fsm_saida_moore;
    localparam int DATA_W = 16;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_ready;
    logic              tx_valid;
    logic              tx_out_ack;
    logic [ADDR_W:0]   tx_count;
    logic [ADDR_W:0]   tx_next_count;
    logic [DATA_W-1:0] tx_bram_rd_data;
    logic              gen_done;

    logic              out_ack;
    logic [ADDR_W:0]   count;
    logic [ADDR_W:0]   next_count;
    logic [DATA_W-1:0] bram_rd_data;
    logic              out_req;
    logic              dec;
    logic              rd_en;
    logic [DATA_W-1:0] out_data;

    logic              mon_valid;
    logic              mon_out_ack;
    logic [ADDR_W:0]   mon_count;
    logic [ADDR_W:0]   mon_next_count;
    logic [DATA_W-1:0] mon_bram_rd_data;
    logic              mon_out_req;
    logic              mon_dec;
    logic              mon_rd_en;
    logic [DATA_W-1:0] mon_out_data;
    int                pass_count;
    int                fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_generator (.done(gen_done), .*);
    tb_driver    #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_driver    (.*);

    // Adaptação sinais planos <-> structs do DUV
    req_ack_s2m_t duv_ack_s2m;
    req_ack_m2s_t duv_req_m2s;
    assign duv_ack_s2m.ack = out_ack;
    assign out_req         = duv_req_m2s.req;
    assign out_data        = duv_req_m2s.data;

    fsm_saida_moore #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) duv (
        .clk          (clk),
        .rst_n        (rst_n),
        .req_ack_out_s2m_sync (duv_ack_s2m),
        .count        (count),
        .bram_rd_data (bram_rd_data),
        .req_ack_out_m2s      (duv_req_m2s),
        .dec          (dec),
        .rd_en        (rd_en)
    );

    tb_monitor #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_fsm_saida_moore.vcd");
        $dumpvars(0, tb_fsm_saida_moore);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        wait (gen_done);
        repeat (3) @(posedge clk);

        $display("Resumo: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0) begin
            $display("TESTBENCH PASSED");
        end else begin
            $display("TESTBENCH FAILED");
        end
        $finish;
    end
endmodule
