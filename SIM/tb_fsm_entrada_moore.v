`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. SENDER (Generator): gera transações de estímulo para o Driver
// -----------------------------------------------------------------------------
module tb_sender #(
    parameter ADDR_W = 4
)(
    input  wire            clk,
    input  wire            rst_n,
    input  wire            drv_ready,
    output reg             tx_valid,
    output reg  [ADDR_W:0] tx_next_count,
    output reg             tx_in_valid,
    output reg             done
);
    integer step;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step          <= 0;
            tx_valid      <= 1'b0;
            tx_next_count <= 5'd0;
            tx_in_valid   <= 1'b0;
            done          <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            case (step)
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
    parameter ADDR_W = 4
)(
    input  wire            clk,
    input  wire            rst_n,
    input  wire            tx_valid,
    input  wire [ADDR_W:0] tx_next_count,
    input  wire            tx_in_valid,
    output wire            drv_ready,
    output reg             in_valid,
    output reg  [ADDR_W:0] next_count
);
    assign drv_ready = rst_n;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_valid   <= 1'b0;
            next_count <= 5'd0;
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
    parameter ADDR_W = 4
)(
    input  wire            clk,
    input  wire            rst_n,
    input  wire            in_valid,
    input  wire [ADDR_W:0] next_count,
    input  wire            in_ready,
    input  wire            inc,
    input  wire            wr_en,
    output reg             mon_valid,
    output reg             mon_in_valid,
    output reg  [ADDR_W:0] mon_next_count,
    output reg             mon_in_ready,
    output reg             mon_inc,
    output reg             mon_wr_en
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mon_valid      <= 1'b0;
            mon_in_valid   <= 1'b0;
            mon_next_count <= 5'd0;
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
    parameter ADDR_W = 4
)(
    input  wire            clk,
    input  wire            rst_n,
    input  wire            mon_valid,
    input  wire            mon_in_valid,
    input  wire [ADDR_W:0] mon_next_count,
    input  wire            mon_in_ready,
    input  wire            mon_inc,
    input  wire            mon_wr_en,
    output integer         pass_count,
    output integer         fail_count
);
    localparam WR_ACCEPT = 1'b0;
    localparam WR_FULL   = 1'b1;

    reg ref_state;
    reg exp_in_ready;
    reg exp_inc;
    reg exp_wr_en;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ref_state  <= WR_ACCEPT;
            pass_count <= 0;
            fail_count <= 0;
        end else if (mon_valid) begin
            exp_in_ready = (ref_state == WR_ACCEPT);
            exp_inc      = (ref_state == WR_ACCEPT) && mon_in_valid && (mon_next_count <= 5'd16);
            exp_wr_en    = exp_inc;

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
    localparam ADDR_W = 4;

    reg clk;
    reg rst_n;

    wire            drv_ready;
    wire            tx_valid;
    wire [ADDR_W:0] tx_next_count;
    wire            tx_in_valid;
    wire            sender_done;

    wire            in_valid;
    wire [ADDR_W:0] next_count;
    wire            in_ready;
    wire            inc;
    wire            wr_en;

    wire            mon_valid;
    wire            mon_in_valid;
    wire [ADDR_W:0] mon_next_count;
    wire            mon_in_ready;
    wire            mon_inc;
    wire            mon_wr_en;

    integer pass_count;
    integer fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_sender #(.ADDR_W(ADDR_W)) u_sender (
        .clk           (clk),
        .rst_n         (rst_n),
        .drv_ready     (drv_ready),
        .tx_valid      (tx_valid),
        .tx_next_count (tx_next_count),
        .tx_in_valid   (tx_in_valid),
        .done          (sender_done)
    );

    tb_driver #(.ADDR_W(ADDR_W)) u_driver (
        .clk           (clk),
        .rst_n         (rst_n),
        .tx_valid      (tx_valid),
        .tx_next_count (tx_next_count),
        .tx_in_valid   (tx_in_valid),
        .drv_ready     (drv_ready),
        .in_valid      (in_valid),
        .next_count    (next_count)
    );

    fsm_entrada_moore #(.ADDR_W(ADDR_W)) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .in_valid   (in_valid),
        .next_count (next_count),
        .in_ready   (in_ready),
        .inc        (inc),
        .wr_en      (wr_en)
    );

    tb_monitor #(.ADDR_W(ADDR_W)) u_monitor (
        .clk            (clk),
        .rst_n          (rst_n),
        .in_valid       (in_valid),
        .next_count     (next_count),
        .in_ready       (in_ready),
        .inc            (inc),
        .wr_en          (wr_en),
        .mon_valid      (mon_valid),
        .mon_in_valid   (mon_in_valid),
        .mon_next_count (mon_next_count),
        .mon_in_ready   (mon_in_ready),
        .mon_inc        (mon_inc),
        .mon_wr_en      (mon_wr_en)
    );

    tb_checker #(.ADDR_W(ADDR_W)) u_checker (
        .clk            (clk),
        .rst_n          (rst_n),
        .mon_valid      (mon_valid),
        .mon_in_valid   (mon_in_valid),
        .mon_next_count (mon_next_count),
        .mon_in_ready   (mon_in_ready),
        .mon_inc        (mon_inc),
        .mon_wr_en      (mon_wr_en),
        .pass_count     (pass_count),
        .fail_count     (fail_count)
    );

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
