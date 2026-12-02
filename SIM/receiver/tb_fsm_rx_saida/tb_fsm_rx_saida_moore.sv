`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    output logic              tx_valid,
    output logic              tx_rx_done,
    output logic              tx_out_ready,
    output logic [ADDR_W:0]   tx_count,
    output logic [DATA_W-1:0] tx_bram_data,
    output logic              done
);
    int step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step         <= 0;
            tx_valid     <= 1'b0;
            tx_rx_done   <= 1'b0;
            tx_out_ready <= 1'b0;
            tx_count     <= '0;
            tx_bram_data <= '0;
            done         <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            case (step)
                0: begin tx_rx_done <= 1'b0; tx_out_ready <= 1'b0; tx_count <= 5'd0; tx_bram_data <= 16'h0000; end
                1: begin tx_rx_done <= 1'b1; tx_out_ready <= 1'b0; tx_count <= 5'd2; tx_bram_data <= 16'h1111; end // TX_IDLE -> TX_VALID
                2: begin tx_rx_done <= 1'b0; tx_out_ready <= 1'b0; tx_count <= 5'd2; tx_bram_data <= 16'h2222; end // hold
                3: begin tx_rx_done <= 1'b0; tx_out_ready <= 1'b1; tx_count <= 5'd2; tx_bram_data <= 16'h2222; end // rd_en=1, carrega 2222
                4: begin tx_rx_done <= 1'b0; tx_out_ready <= 1'b1; tx_count <= 5'd1; tx_bram_data <= 16'h0000; end // rd_en=1, TX_VALID -> TX_DONE
                5: begin tx_rx_done <= 1'b0; tx_out_ready <= 1'b0; tx_count <= 5'd0; tx_bram_data <= 16'h0000; end // TX_DONE -> TX_IDLE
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
// 2. DRIVER
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic              tx_rx_done,
    input  logic              tx_out_ready,
    input  logic [ADDR_W:0]   tx_count,
    input  logic [DATA_W-1:0] tx_bram_data,
    output logic              drv_ready,
    output logic              rx_done,
    output logic              out_ready,
    output logic [ADDR_W:0]   count,
    output logic [DATA_W-1:0] bram_rd_data
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_done      <= 1'b0;
            out_ready       <= 1'b0;
            count        <= '0;
            bram_rd_data <= '0;
        end else if (tx_valid) begin
            rx_done           <= tx_rx_done;
            out_ready       <= tx_out_ready;
            count             <= tx_count;
            bram_rd_data      <= tx_bram_data;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              rx_done,
    input  logic              out_ready,
    input  logic [ADDR_W:0]   count,
    input  logic [DATA_W-1:0] bram_rd_data,
    input  logic              out_valid,
    input  logic              out_done,
    input  logic              rd_en,
    input  logic [DATA_W-1:0] data_out,
    output logic              mon_valid,
    output logic              mon_rst_n,
    output logic              mon_rx_done,
    output logic              mon_out_ready,
    output logic [ADDR_W:0]   mon_count,
    output logic [DATA_W-1:0] mon_bram_data,
    output logic              mon_out_valid,
    output logic              mon_out_done,
    output logic              mon_rd_en,
    output logic [DATA_W-1:0] mon_data_out
);
    always_ff @(posedge clk) begin
        mon_valid     <= 1'b1;
        mon_rst_n     <= rst_n;
        mon_rx_done   <= rx_done;
        mon_out_ready <= out_ready;
        mon_count     <= count;
        mon_bram_data <= bram_rd_data;
        mon_out_valid <= out_valid;
        mon_out_done  <= out_done;
        mon_rd_en       <= rd_en;
        mon_data_out  <= data_out;
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              mon_valid,
    input  logic              mon_rst_n,
    input  logic              mon_rx_done,
    input  logic              mon_out_ready,
    input  logic [ADDR_W:0]   mon_count,
    input  logic [DATA_W-1:0] mon_bram_data,
    input  logic              mon_out_valid,
    input  logic              mon_out_done,
    input  logic              mon_rd_en,
    input  logic [DATA_W-1:0] mon_data_out,
    output int                pass_count,
    output int                fail_count
);
    int exp_out_valid;
    int exp_out_done;
    int exp_rd_en;
    int exp_data_out;

    initial begin
        pass_count = 0;
        fail_count = 0;
    end

    always @(posedge clk) begin
        if (mon_valid) begin
            $golden_rx_saida(
                mon_rst_n,
                mon_rx_done,
                mon_out_ready,
                mon_count,
                mon_bram_data,
                exp_out_valid,
                exp_out_done,
                exp_rd_en,
                exp_data_out
            );

            if (mon_out_valid === exp_out_valid[0] &&
                mon_out_done  === exp_out_done[0]  &&
                mon_rd_en       === exp_rd_en[0]       &&
                mon_data_out  === exp_data_out[DATA_W-1:0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] t=%0t | duv(v=%b d=%b rd_en=%b data=%h) EXP(v=%b d=%b rd_en=%b data=%h)",
                         $time,
                         mon_out_valid, mon_out_done, mon_rd_en, mon_data_out,
                         exp_out_valid[0], exp_out_done[0], exp_rd_en[0], exp_data_out[DATA_W-1:0]);
            end
        end
    end

    task automatic report();
        $display("Resumo RX Saida: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");
    endtask
endmodule

// -----------------------------------------------------------------------------
// 5. TOP
// -----------------------------------------------------------------------------
module tb_fsm_rx_saida_moore;
    localparam int DATA_W = 16;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_ready;
    logic              tx_valid;
    logic              tx_rx_done;
    logic              tx_out_ready;
    logic [ADDR_W:0]   tx_count;
    logic [DATA_W-1:0] tx_bram_data;
    logic              gen_done;

    logic              rx_done;
    logic              out_ready;
    logic [ADDR_W:0]   count;
    logic [DATA_W-1:0] bram_rd_data;
    logic              out_valid;
    logic              out_done;
    logic              rd_en;
    logic [DATA_W-1:0] data_out;

    logic              mon_valid;
    logic              mon_rst_n;
    logic              mon_rx_done;
    logic              mon_out_ready;
    logic [ADDR_W:0]   mon_count;
    logic [DATA_W-1:0] mon_bram_data;
    logic              mon_out_valid;
    logic              mon_out_done;
    logic              mon_rd_en;
    logic [DATA_W-1:0] mon_data_out;
    int                pass_count;
    int                fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_generator (.done(gen_done), .*);
    tb_driver    #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_driver    (.*);

    fsm_rx_saida_moore #(
        .DATA_W(DATA_W),
        .ADDR_W(ADDR_W)
    ) duv (.*);

    tb_monitor #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/receiver/tb_fsm_rx_saida/tb_fsm_rx_saida_moore.vcd");
        $dumpvars(0, tb_fsm_rx_saida_moore);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        wait (gen_done);
        repeat (2) @(posedge clk);
        u_checker.report();
        $finish;
    end
endmodule
