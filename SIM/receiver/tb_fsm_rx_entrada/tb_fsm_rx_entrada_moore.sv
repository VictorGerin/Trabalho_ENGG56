`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    output logic              tx_valid,
    output logic              tx_in_req,
    output logic [ADDR_W:0]   tx_count,
    output logic              tx_out_done,
    output logic              done
);
    int step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step        <= 0;
            tx_valid    <= 1'b0;
            tx_in_req   <= 1'b0;
            tx_count    <= '0;
            tx_out_done <= 1'b0;
            done        <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            case (step)
                0: begin tx_in_req <= 1'b0; tx_count <= 5'd0;  tx_out_done <= 1'b0; end
                1: begin tx_in_req <= 1'b1; tx_count <= 5'd0;  tx_out_done <= 1'b0; end // RX_WAIT_REQ -> RX_WRITE
                2: begin tx_in_req <= 1'b1; tx_count <= 5'd1;  tx_out_done <= 1'b0; end // RX_WRITE -> RX_ACK
                3: begin tx_in_req <= 1'b0; tx_count <= 5'd1;  tx_out_done <= 1'b0; end // RX_ACK -> RX_WAIT_REQ
                4: begin tx_in_req <= 1'b1; tx_count <= 5'd15; tx_out_done <= 1'b0; end // RX_WAIT_REQ -> RX_WRITE
                5: begin tx_in_req <= 1'b1; tx_count <= 5'd16; tx_out_done <= 1'b0; end // RX_WRITE -> RX_ACK
                6: begin tx_in_req <= 1'b0; tx_count <= 5'd16; tx_out_done <= 1'b0; end // RX_ACK -> RX_DONE_ST
                7: begin tx_in_req <= 1'b0; tx_count <= 5'd16; tx_out_done <= 1'b0; end // RX_DONE_ST
                8: begin tx_in_req <= 1'b0; tx_count <= 5'd0;  tx_out_done <= 1'b1; end // RX_DONE_ST -> RX_WAIT_REQ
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
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic              tx_in_req,
    input  logic [ADDR_W:0]   tx_count,
    input  logic              tx_out_done,
    output logic              drv_ready,
    output req_ack_m2s_t      req_ack_in_m2s_sync,
    output logic [ADDR_W:0]   count,
    output logic              out_done
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            req_ack_in_m2s_sync <= '0;
            count       <= '0;
            out_done    <= 1'b0;
        end else if (tx_valid) begin
            req_ack_in_m2s_sync.req <= tx_in_req;
            count           <= tx_count;
            out_done        <= tx_out_done;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  req_ack_m2s_t      req_ack_in_m2s_sync,
    input  req_ack_s2m_t      req_ack_in_s2m,
    input  logic [ADDR_W:0]   count,
    input  logic              out_done,
    input  logic              wr_en,
    input  logic              rx_done,
    output logic              mon_valid,
    output logic              mon_rst_n,
    output logic              mon_in_req,
    output logic [ADDR_W:0]   mon_count,
    output logic              mon_out_done,
    output logic              mon_in_ack,
    output logic              mon_wr_en,
    output logic              mon_rx_done
);
    always_ff @(posedge clk) begin
        mon_valid    <= 1'b1;
        mon_rst_n    <= rst_n;
        mon_in_req   <= req_ack_in_m2s_sync.req;
        mon_count    <= count;
        mon_out_done <= out_done;
        mon_in_ack   <= req_ack_in_s2m.ack;
        mon_wr_en    <= wr_en;
        mon_rx_done  <= rx_done;
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              mon_valid,
    input  logic              mon_rst_n,
    input  logic              mon_in_req,
    input  logic [ADDR_W:0]   mon_count,
    input  logic              mon_out_done,
    input  logic              mon_in_ack,
    input  logic              mon_wr_en,
    input  logic              mon_rx_done,
    output int                pass_count,
    output int                fail_count
);
    int exp_in_ack;
    int exp_wr_en;
    int exp_rx_done;

    initial begin
        pass_count = 0;
        fail_count = 0;
    end

    always @(posedge clk) begin
        if (mon_valid) begin
            $golden_rx_entrada(
                mon_rst_n,
                mon_in_req,
                mon_count,
                mon_out_done,
                exp_in_ack,
                exp_wr_en,
                exp_rx_done
            );

            if (mon_in_ack  === exp_in_ack[0] &&
                mon_wr_en   === exp_wr_en[0]  &&
                mon_rx_done === exp_rx_done[0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] t=%0t req=%b cnt=%0d out_d=%b | duv(ack=%b wr=%b rx_d=%b) EXP(ack=%b wr=%b rx_d=%b)",
                         $time, mon_in_req, mon_count, mon_out_done,
                         mon_in_ack, mon_wr_en, mon_rx_done,
                         exp_in_ack[0], exp_wr_en[0], exp_rx_done[0]);
            end
        end
    end

    task automatic report();
        $display("Resumo RX Entrada: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");
    endtask
endmodule

// -----------------------------------------------------------------------------
// 5. TOP
// -----------------------------------------------------------------------------
module tb_fsm_rx_entrada_moore;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_ready;
    logic              tx_valid;
    logic              tx_in_req;
    logic [ADDR_W:0]   tx_count;
    logic              tx_out_done;
    logic              gen_done;

    req_ack_m2s_t      req_ack_in_m2s_sync;
    req_ack_s2m_t      req_ack_in_s2m;
    logic [ADDR_W:0]   count;
    logic              out_done;
    logic              wr_en;
    logic              rx_done;

    logic              mon_valid;
    logic              mon_rst_n;
    logic              mon_in_req;
    logic [ADDR_W:0]   mon_count;
    logic              mon_out_done;
    logic              mon_in_ack;
    logic              mon_wr_en;
    logic              mon_rx_done;
    int                pass_count;
    int                fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.ADDR_W(ADDR_W)) u_generator (.done(gen_done), .*);
    tb_driver    #(.ADDR_W(ADDR_W)) u_driver    (.*);

    fsm_rx_entrada_moore #(
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) duv (.*);

    tb_monitor #(.ADDR_W(ADDR_W)) u_monitor (.*);
    tb_checker #(.ADDR_W(ADDR_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/receiver/tb_fsm_rx_entrada/tb_fsm_rx_entrada_moore.vcd");
        $dumpvars(0, tb_fsm_rx_entrada_moore);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        wait (gen_done);
        repeat (2) @(posedge clk);
        u_checker.report();
        $finish;
    end
endmodule
