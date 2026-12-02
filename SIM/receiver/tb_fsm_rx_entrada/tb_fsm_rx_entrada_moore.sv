`timescale 1ns / 1ps

// =============================================================================
// Testbench: fsm_rx_entrada_moore (Generator C/VPI + 2 filas + Golden C)
// =============================================================================

module tb_generator;
    int nrand, seed;
    int f[0:10];

    initial begin
        if (!$value$plusargs("NRAND=%d", nrand)) nrand = 100;
        if (!$value$plusargs("SEED=%d",  seed))  seed  = 12648430;
        $q_clear(0);
        $gen_fsm_rx_entrada_init(nrand, seed);
        do begin
            $gen_fsm_rx_entrada_next(f[0], f[1], f[2], f[3], f[4],
                                     f[5], f[6], f[7], f[8], f[9], f[10]);
            $q_push(0, f[0], f[1], f[2], f[3], f[4],
                       f[5], f[6], f[7], f[8], f[9], f[10]);
        end while (f[0] != -1);
    end
endmodule

module tb_driver #(
    parameter int DEPTH  = 16,
    parameter int ADDR_W = 4
)(
    input  logic            clk,
    output logic            rst_n,
    output logic            in_req_sync,
    output logic [ADDR_W:0] count,
    input  logic            in_ack,
    input  logic            wr_en,
    input  logic            rx_done,
    output logic            done,
    output int              n_txns,
    output int              n_aborted
);
    int id, n_words, hi_min, hi_max, lo_min, lo_max;
    int rst_point, rst_arg, rst_len, req_at_rst, seed;
    int w, waited, extra, aborted;

    // Modelo simples de count (como no receiver.sv)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            count <= '0;
        else if (wr_en && count < DEPTH)
            count <= count + 5'd1;
    end

    task automatic apply_reset(input int len_cyc, input int hold_req);
        begin
            in_req_sync = hold_req ? 1'b1 : 1'b0;
            if (len_cyc == 0) begin
                #2; rst_n = 1'b0; #1; rst_n = 1'b1;
                @(negedge clk);
            end else begin
                @(negedge clk);
                rst_n = 1'b0;
                repeat (len_cyc) @(negedge clk);
                rst_n = 1'b1;
            end
            in_req_sync = 1'b0;
            @(negedge clk);
        end
    endtask

    initial begin
        rst_n       = 1'b0;
        in_req_sync = 1'b0;
        done        = 1'b0;
        n_txns      = 0;
        n_aborted   = 0;
        #1;

        begin : drv_loop
            forever begin
                while ($q_empty(0)) @(negedge clk);
                $q_pop(0, id, n_words, hi_min, hi_max, lo_min, lo_max,
                          rst_point, rst_arg, rst_len, req_at_rst, seed);
                if (id == -1) disable drv_loop;

                n_txns++;
                $rnd_seed(0, seed);
                aborted = 0;

                apply_reset(rst_len, req_at_rst);

                begin : tx_body
                    for (w = 0; w < n_words; w++) begin
                        extra = $rnd_range(0, lo_min, lo_max);
                        repeat (extra) @(negedge clk);

                        // Sobe REQ
                        in_req_sync = 1'b1;
                        waited = 0;
                        do begin
                            @(negedge clk);
                            waited++;
                        end while (!in_ack && waited < 10);

                        if (rst_point == 2 && w == rst_arg && in_ack) begin
                            aborted = 1;
                            apply_reset(rst_len, 0);
                            disable tx_body;
                        end

                        extra = $rnd_range(0, hi_min, hi_max);
                        repeat (extra) @(negedge clk);

                        // Desce REQ
                        in_req_sync = 1'b0;
                        waited = 0;
                        do begin
                            @(negedge clk);
                            waited++;
                        end while (in_ack && waited < 10);

                        if (rst_point == 1 && (w + 1) == rst_arg) begin
                            aborted = 1;
                            apply_reset(rst_len, 0);
                            disable tx_body;
                        end
                    end
                end

                if (aborted) n_aborted++;
                else repeat (3) @(negedge clk);
            end
        end

        repeat (5) @(negedge clk);
        done = 1'b1;
    end
endmodule

module tb_monitor #(
    parameter int ADDR_W = 4
)(
    input logic            clk,
    input logic            rst_n,
    input logic            in_req_sync,
    input logic [ADDR_W:0] count,
    input logic            in_ack,
    input logic            wr_en,
    input logic            rx_done
);
    initial $q_clear(1);

    always @(posedge clk) begin
        $q_push(1, int'(rst_n), int'(in_req_sync), int'(count),
                   int'(in_ack), int'(wr_en), int'(rx_done));
    end

    always @(negedge rst_n) begin
        #1;
        $q_push(1, 0, int'(in_req_sync), int'(count),
                   int'(in_ack), int'(wr_en), int'(rx_done));
    end
endmodule

module tb_checker (
    input  logic clk,
    input  logic done,
    output int   pass_cnt,
    output int   fail_cnt
);
    int s_rst_n, s_req, s_cnt, s_ack, s_wr_en, s_rx_done;
    int exp_ack, exp_wr_en, exp_rx_done;

    task automatic drain_queue;
        while (!$q_empty(1)) begin
            $q_pop(1, s_rst_n, s_req, s_cnt, s_ack, s_wr_en, s_rx_done);
            $golden_rx_entrada(s_rst_n, s_req, s_cnt,
                               exp_ack, exp_wr_en, exp_rx_done);

            if (s_ack !== exp_ack || s_wr_en !== exp_wr_en || s_rx_done !== exp_rx_done) begin
                $display("[FAIL] t=%0t rst_n=%0d req=%0d cnt=%0d | DUV(ack=%0d wr=%0d done=%0d) != EXP(ack=%0d wr=%0d done=%0d)",
                         $time, s_rst_n, s_req, s_cnt,
                         s_ack, s_wr_en, s_rx_done,
                         exp_ack, exp_wr_en, exp_rx_done);
                fail_cnt++;
            end else begin
                pass_cnt++;
            end
        end
    endtask

    initial begin
        pass_cnt = 0;
        fail_cnt = 0;
        wait (done === 1'b1);
        @(posedge clk);
        drain_queue();
    end

    always @(posedge clk) drain_queue();
endmodule

module tb_fsm_rx_entrada_moore;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic            clk = 1'b0;
    always #5 clk = ~clk;

    logic            rst_n;
    logic            in_req_sync;
    logic [ADDR_W:0] count;
    logic            in_ack, wr_en, rx_done;
    logic            drv_done;
    int              n_txns, n_aborted, pass_cnt, fail_cnt;

    tb_generator u_gen ();

    tb_driver #(.DEPTH(DEPTH), .ADDR_W(ADDR_W)) u_drv (
        .clk(clk), .rst_n(rst_n), .in_req_sync(in_req_sync), .count(count),
        .in_ack(in_ack), .wr_en(wr_en), .rx_done(rx_done),
        .done(drv_done), .n_txns(n_txns), .n_aborted(n_aborted)
    );

    fsm_rx_entrada_moore #(.DEPTH(DEPTH), .ADDR_W(ADDR_W)) duv (
        .clk(clk), .rst_n(rst_n), .in_req_sync(in_req_sync), .in_ack(in_ack),
        .count(count), .wr_en(wr_en), .rx_done(rx_done)
    );

    tb_monitor #(.ADDR_W(ADDR_W)) u_mon (
        .clk(clk), .rst_n(rst_n), .in_req_sync(in_req_sync), .count(count),
        .in_ack(in_ack), .wr_en(wr_en), .rx_done(rx_done)
    );

    tb_checker u_chk (
        .clk(clk), .done(drv_done), .pass_cnt(pass_cnt), .fail_cnt(fail_cnt)
    );

    initial begin
        $dumpfile("SIM/receiver/tb_fsm_rx_entrada/tb_fsm_rx_entrada_moore.vcd");
        $dumpvars(0, tb_fsm_rx_entrada_moore);
        wait (drv_done === 1'b1);
        repeat (3) @(posedge clk);
        $display("Transacoes: %0d (%0d abortadas por reset)", n_txns, n_aborted);
        $display("Resumo RX Entrada: PASS=%0d, FAIL=%0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("TESTBENCH PASSED");
        else               $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
