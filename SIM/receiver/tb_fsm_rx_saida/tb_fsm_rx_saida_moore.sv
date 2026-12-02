`timescale 1ns / 1ps

// =============================================================================
// Testbench: fsm_rx_saida_moore (Generator C/VPI + 2 filas + Golden C)
// =============================================================================

module tb_generator;
    int nrand, seed;
    int f[0:9];

    initial begin
        if (!$value$plusargs("NRAND=%d", nrand)) nrand = 100;
        if (!$value$plusargs("SEED=%d",  seed))  seed  = 12648430;
        $q_clear(0);
        $gen_fsm_rx_saida_init(nrand, seed);
        do begin
            $gen_fsm_rx_saida_next(f[0], f[1], f[2], f[3], f[4],
                                   f[5], f[6], f[7], f[8], f[9]);
            $q_push(0, f[0], f[1], f[2], f[3], f[4],
                       f[5], f[6], f[7], f[8], f[9]);
        end while (f[0] != -1);
    end
endmodule

module tb_driver #(
    parameter int ADDR_W = 4
)(
    input  logic            clk,
    output logic            rst_n,
    output logic            rx_done,
    output logic            out_ready,
    output logic [ADDR_W:0] count,
    input  logic            out_valid,
    input  logic            out_done,
    input  logic            rd_en,
    output logic            done,
    output int              n_txns,
    output int              n_aborted
);
    int id, n_words, gmin, gmax, rx_dly;
    int rst_point, rst_arg, rst_len, rdy_at_rst, seed;
    int read_cnt, gap, waited, aborted;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            count <= '0;
        else if (rd_en && count > 0)
            count <= count - 5'd1;
    end

    task automatic apply_reset(input int len_cyc, input int hold_rdy);
        begin
            rx_done   = 1'b0;
            out_ready = hold_rdy ? 1'b1 : 1'b0;
            if (len_cyc == 0) begin
                #2; rst_n = 1'b0; #1; rst_n = 1'b1;
                @(negedge clk);
            end else begin
                @(negedge clk);
                rst_n = 1'b0;
                repeat (len_cyc) @(negedge clk);
                rst_n = 1'b1;
            end
            @(negedge clk);
        end
    endtask

    initial begin
        rst_n     = 1'b0;
        rx_done   = 1'b0;
        out_ready = 1'b0;
        count     = '0;
        done      = 1'b0;
        n_txns    = 0;
        n_aborted = 0;
        #1;

        begin : drv_loop
            forever begin
                while ($q_empty(0)) @(negedge clk);
                $q_pop(0, id, n_words, gmin, gmax, rx_dly,
                          rst_point, rst_arg, rst_len, rdy_at_rst, seed);
                if (id == -1) disable drv_loop;

                n_txns++;
                $rnd_seed(0, seed);
                aborted = 0;

                apply_reset(rst_len, rdy_at_rst);

                // Carrega count inicial (simulando palavras ja recebidas)
                count = n_words[ADDR_W:0];
                repeat (rx_dly) @(negedge clk);
                rx_done = 1'b1;

                if (n_words == 0) begin
                    repeat (4) @(negedge clk);
                end else begin : tx_body
                    read_cnt = 0;
                    waited   = 0;
                    while (read_cnt < n_words && waited < 400) begin
                        gap = $rnd_range(0, gmin, gmax);
                        if (gap > 0) begin
                            out_ready = 1'b0;
                            repeat (gap) begin
                                @(negedge clk);
                                waited++;
                            end
                        end
                        out_ready = 1'b1;
                        @(posedge clk);
                        if (out_valid && out_ready) read_cnt++;
                        @(negedge clk);
                        waited++;

                        if (rst_point == 1 && read_cnt == rst_arg) begin
                            aborted = 1;
                            apply_reset(rst_len, 0);
                            disable tx_body;
                        end
                    end

                    out_ready = 1'b0;
                    if (rst_point == 2) begin
                        aborted = 1;
                        apply_reset(rst_len, 0);
                    end else begin
                        repeat (3) @(negedge clk);
                    end
                end

                if (aborted) n_aborted++;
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
    input logic            rx_done,
    input logic            out_ready,
    input logic [ADDR_W:0] count,
    input logic            out_valid,
    input logic            out_done,
    input logic            rd_en,
    input logic            load_data
);
    initial $q_clear(1);

    always @(posedge clk) begin
        $q_push(1, int'(rst_n), int'(rx_done), int'(out_ready), int'(count),
                   int'(out_valid), int'(out_done), int'(rd_en), int'(load_data));
    end

    always @(negedge rst_n) begin
        #1;
        $q_push(1, 0, int'(rx_done), int'(out_ready), int'(count),
                   int'(out_valid), int'(out_done), int'(rd_en), int'(load_data));
    end
endmodule

module tb_checker (
    input  logic clk,
    input  logic done,
    output int   pass_cnt,
    output int   fail_cnt
);
    int s_rst_n, s_rx_done, s_rdy, s_cnt, s_valid, s_done, s_rd_en, s_load;
    int exp_valid, exp_done, exp_rd_en, exp_load;

    task automatic drain_queue;
        while (!$q_empty(1)) begin
            $q_pop(1, s_rst_n, s_rx_done, s_rdy, s_cnt,
                      s_valid, s_done, s_rd_en, s_load);
            $golden_rx_saida(s_rst_n, s_rx_done, s_rdy, s_cnt,
                             exp_valid, exp_done, exp_rd_en, exp_load);

            if (s_valid !== exp_valid || s_done !== exp_done ||
                s_rd_en !== exp_rd_en || s_load !== exp_load) begin
                $display("[FAIL] t=%0t rst_n=%0d rx_done=%0d rdy=%0d cnt=%0d | DUV(v=%0d d=%0d rd=%0d ld=%0d) != EXP(v=%0d d=%0d rd=%0d ld=%0d)",
                         $time, s_rst_n, s_rx_done, s_rdy, s_cnt,
                         s_valid, s_done, s_rd_en, s_load,
                         exp_valid, exp_done, exp_rd_en, exp_load);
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

module tb_fsm_rx_saida_moore;
    localparam int ADDR_W = 4;

    logic            clk = 1'b0;
    always #5 clk = ~clk;

    logic            rst_n, rx_done, out_ready;
    logic [ADDR_W:0] count;
    logic            out_valid, out_done, rd_en, load_data;
    logic            drv_done;
    int              n_txns, n_aborted, pass_cnt, fail_cnt;

    tb_generator u_gen ();

    tb_driver #(.ADDR_W(ADDR_W)) u_drv (
        .clk(clk), .rst_n(rst_n), .rx_done(rx_done), .out_ready(out_ready),
        .count(count), .out_valid(out_valid), .out_done(out_done),
        .rd_en(rd_en), .done(drv_done), .n_txns(n_txns), .n_aborted(n_aborted)
    );

    fsm_rx_saida_moore #(.ADDR_W(ADDR_W)) duv (
        .clk(clk), .rst_n(rst_n), .rx_done(rx_done), .out_ready(out_ready),
        .count(count), .out_valid(out_valid), .out_done(out_done),
        .rd_en(rd_en), .load_data(load_data)
    );

    tb_monitor #(.ADDR_W(ADDR_W)) u_mon (
        .clk(clk), .rst_n(rst_n), .rx_done(rx_done), .out_ready(out_ready),
        .count(count), .out_valid(out_valid), .out_done(out_done),
        .rd_en(rd_en), .load_data(load_data)
    );

    tb_checker u_chk (
        .clk(clk), .done(drv_done), .pass_cnt(pass_cnt), .fail_cnt(fail_cnt)
    );

    initial begin
        $dumpfile("SIM/receiver/tb_fsm_rx_saida/tb_fsm_rx_saida_moore.vcd");
        $dumpvars(0, tb_fsm_rx_saida_moore);
        wait (drv_done === 1'b1);
        repeat (3) @(posedge clk);
        $display("Transacoes: %0d (%0d abortadas por reset)", n_txns, n_aborted);
        $display("Resumo RX Saida: PASS=%0d, FAIL=%0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("TESTBENCH PASSED");
        else               $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
