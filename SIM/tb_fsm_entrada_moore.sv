`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. SENDER (Generator): gera transações de estímulo para o Driver
// -----------------------------------------------------------------------------
module tb_sender #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    output logic              tx_valid,
    output logic [ADDR_W:0]   tx_next_count,
    output logic              tx_in_valid,
    output logic              done
);
    int step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step          <= 0;
            tx_valid      <= 1'b0;
            tx_next_count <= '0;
            tx_in_valid   <= 1'b0;
            done          <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            unique case (step)
                // Idle em WR_ACCEPT
                0: begin tx_in_valid <= 1'b0; tx_next_count <= 5'd0;  end
                // Escritas válidas em WR_ACCEPT (count < 16)
                1: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd1;  end
                2: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd5;  end
                3: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd15; end
                // Transição WR_ACCEPT -> WR_FULL (next_count == 16)
                4: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd16; end
                // Permanência em WR_FULL
                5: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd16; end
                6: begin tx_in_valid <= 1'b0; tx_next_count <= 5'd16; end
                // Retorno WR_FULL -> WR_ACCEPT (next_count < 16)
                7: begin tx_in_valid <= 1'b0; tx_next_count <= 5'd15; end
                // Nova escrita após retorno
                8: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd16; end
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
// 2. DRIVER: converte transações do Sender em sinais de entrada do DUT
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic [ADDR_W:0]   tx_next_count,
    input  logic              tx_in_valid,
    output logic              drv_ready,
    output logic              in_valid,
    output logic [ADDR_W:0]   next_count
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_valid   <= 1'b0;
            next_count <= '0;
        end else if (tx_valid) begin
            in_valid   <= tx_in_valid;
            next_count <= tx_next_count;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os pinos do DUT e repassa ao Checker
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_valid,
    input  logic [ADDR_W:0]   next_count,
    input  logic              in_ready,
    input  logic              inc,
    input  logic              wr_en,
    output logic              mon_valid,
    output logic              mon_in_valid,
    output logic [ADDR_W:0]   mon_next_count,
    output logic              mon_in_ready,
    output logic              mon_inc,
    output logic              mon_wr_en
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mon_valid      <= 1'b0;
            mon_in_valid   <= 1'b0;
            mon_next_count <= '0;
            mon_in_ready   <= 1'b0;
            mon_inc        <= 1'b0;
            mon_wr_en      <= 1'b0;
        end else begin
            mon_valid      <= 1'b1;
            mon_in_valid   <= in_valid;
            mon_next_count <= next_count;
            mon_in_ready   <= in_ready;
            mon_inc        <= inc;
            mon_wr_en      <= wr_en;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER (Scoreboard): modelo de referência da fsm_entrada_moore
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              mon_valid,
    input  logic              mon_in_valid,
    input  logic [ADDR_W:0]   mon_next_count,
    input  logic              mon_in_ready,
    input  logic              mon_inc,
    input  logic              mon_wr_en,
    output int                pass_count,
    output int                fail_count
);
    typedef enum logic {
        WR_ACCEPT = 1'b0,
        WR_FULL   = 1'b1
    } state_t;

    state_t ref_state;
    logic   exp_in_ready;
    logic   exp_inc;
    logic   exp_wr_en;

    always_comb begin
        exp_in_ready = (ref_state == WR_ACCEPT);
        exp_inc      = (ref_state == WR_ACCEPT) && mon_in_valid && (mon_next_count <= 5'd16);
        exp_wr_en    = exp_inc;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ref_state  <= WR_ACCEPT;
            pass_count <= 0;
            fail_count <= 0;
        end else if (mon_valid) begin
            if (mon_in_ready === exp_in_ready &&
                mon_inc      === exp_inc &&
                mon_wr_en    === exp_wr_en) begin
                pass_count <= pass_count + 1;
            end else begin
                fail_count <= fail_count + 1;
                $display("[FAIL] t=%0t | in_valid=%b next_count=%0d | got(ready=%b inc=%b wr_en=%b) exp(ready=%b inc=%b wr_en=%b)",
                         $time, mon_in_valid, mon_next_count,
                         mon_in_ready, mon_inc, mon_wr_en,
                         exp_in_ready, exp_inc, exp_wr_en);
            end

            case (ref_state)
                WR_ACCEPT: if (exp_inc && (mon_next_count == 5'd16)) ref_state <= WR_FULL;
                WR_FULL:   if (mon_next_count < 5'd16)               ref_state <= WR_ACCEPT;
            endcase
        end
    end
endmodule

// -----------------------------------------------------------------------------
// TOP DO TESTBENCH
// -----------------------------------------------------------------------------
module tb_fsm_entrada_moore;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_ready;
    logic              tx_valid;
    logic [ADDR_W:0]   tx_next_count;
    logic              tx_in_valid;
    logic              sender_done;

    logic              in_valid;
    logic [ADDR_W:0]   next_count;
    logic              in_ready;
    logic              inc;
    logic              wr_en;

    logic              mon_valid;
    logic              mon_in_valid;
    logic [ADDR_W:0]   mon_next_count;
    logic              mon_in_ready;
    logic              mon_inc;
    logic              mon_wr_en;

    int pass_count;
    int fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_sender #(.ADDR_W(ADDR_W)) u_sender (.done(sender_done), .*);
    tb_driver #(.ADDR_W(ADDR_W)) u_driver (.*);

    fsm_entrada_moore #(.ADDR_W(ADDR_W)) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .in_valid   (in_valid),
        .next_count (next_count),
        .in_ready   (in_ready),
        .inc        (inc),
        .wr_en      (wr_en)
    );

    tb_monitor #(.ADDR_W(ADDR_W)) u_monitor (.*);
    tb_checker #(.ADDR_W(ADDR_W)) u_checker (.*);

    initial begin
        $dumpfile("tb_fsm_entrada_moore.vcd");
        $dumpvars(0, tb_fsm_entrada_moore);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        wait (sender_done);
        repeat (3) @(posedge clk);

        $display("Resumo: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");

        $finish;
    end
endmodule

