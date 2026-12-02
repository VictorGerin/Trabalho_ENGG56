`timescale 1ns / 1ps

// =============================================================================
// Testbench: top (CDC dual-clock — Generator C/VPI + 2 filas + Scoreboard)
// =============================================================================

module tb_generator;
    int nrand, seed;
    int f[0:13];

    initial begin
        if (!$value$plusargs("NRAND=%d", nrand)) nrand = 50;
        if (!$value$plusargs("SEED=%d",  seed))  seed  = 12648430;
        $q_clear(0);
        $gen_top_init(nrand, seed);
        do begin
            $gen_top_next(f[0], f[1], f[2], f[3], f[4], f[5], f[6],
                          f[7], f[8], f[9], f[10], f[11], f[12], f[13]);
            $q_push(0, f[0], f[1], f[2], f[3], f[4], f[5], f[6],
                       f[7], f[8], f[9], f[10], f[11], f[12], f[13]);
        end while (f[0] != -1);
    end
endmodule

module tb_driver #(
    parameter int DATA_W = 16,
    parameter int BLOCK  = 16
)(
    input  logic              clk_a,
    input  logic              clk_b,
    output int                half_a,
    output int                half_b,
    output int                phase_b,
    output logic              rst_n,
    output logic [DATA_W-1:0] data_in,
    output logic              in_valid,
    input  logic              in_ready,
    input  logic              rx_done,
    input  logic              out_valid,
    output logic              out_ready,
    input  logic              out_done,
    output logic              done,
    output int                n_txns,
    output int                n_aborted,
    output int                drv_fails
);
    int id, t_ha, t_hb, t_pb, n_words, data_mode, seed;
    int in_gmin, in_gmax, out_gmin, out_gmax;
    int rst_point, rst_arg, rst_len;
    int in_acc, out_acc, in_done, out_finished, aborted;

    function automatic logic [DATA_W-1:0] gen_word(input int mode, input int idx, input int rnd_val);
        case (mode)
            0: gen_word = 16'(id * 256 + idx);
            1: gen_word = rnd_val[DATA_W-1:0];
            2: gen_word = 16'h0000;
            3: gen_word = 16'hFFFF;
            4: gen_word = (idx & 1) ? 16'h5555 : 16'hAAAA;
            5: gen_word = 16'h0001 << (idx % 16);
            6: gen_word = ~(16'h0001 << (idx % 16));
            default: gen_word = rnd_val[DATA_W-1:0];
        endcase
    endfunction

    task automatic apply_reset(input int len_cyc);
        begin
            in_valid  = 1'b0;
            data_in   = '0;
            out_ready = 1'b0;
            if (len_cyc == 0) begin
                #2; rst_n = 1'b0; #1; rst_n = 1'b1;
                repeat (3) @(negedge clk_a);
                repeat (3) @(negedge clk_b);
            end else begin
                @(negedge clk_a);
                rst_n = 1'b0;
                repeat (len_cyc) @(negedge clk_a);
                repeat (2) @(negedge clk_b);
                rst_n = 1'b1;
                repeat (3) @(negedge clk_a);
                repeat (3) @(negedge clk_b);
            end
        end
    endtask

    task thread_in;
        int w, gap, waited, rnd_v;
        logic accepted;
        begin
            @(negedge clk_a);
            for (w = 0; w < n_words; w++) begin
                gap = $rnd_range(0, in_gmin, in_gmax);
                if (gap > 0) begin
                    in_valid = 1'b0;
                    repeat (gap) @(negedge clk_a);
                end
                rnd_v    = $rnd_u32(0);
                data_in  = gen_word(data_mode, w, rnd_v);
                in_valid = 1'b1;

                waited = 0;
                do begin
                    if (waited > 0) @(negedge clk_a);
                    accepted = in_ready;
                    @(posedge clk_a);
                    waited++;
                end while (!accepted && waited < 25);

                if (accepted) in_acc++;
                else if (w < BLOCK) begin
                    $display("[DRV FAIL] txn %0d: timeout aceitando palavra %0d", id, w);
                    drv_fails++;
                end
                @(negedge clk_a);
            end
            in_valid = 1'b0;
            data_in  = '0;
            in_done  = 1;
        end
    endtask

    task thread_out;
        int waited, gap;
        begin
            @(negedge clk_b);
            waited = 0;
            while (!rx_done && waited < 2000) begin
                @(negedge clk_b);
                waited++;
            end
            if (!rx_done) begin
                $display("[DRV FAIL] txn %0d: timeout esperando RX_DONE", id);
                drv_fails++;
                out_finished = 1;
            end else begin
                waited = 0;
                while (!out_done && waited < 400) begin
                    gap = $rnd_range(1, out_gmin, out_gmax);
                    if (gap > 0) begin
                        out_ready = 1'b0;
                        repeat (gap) begin
                            @(negedge clk_b);
                            waited++;
                        end
                    end
                    out_ready = 1'b1;
                    @(posedge clk_b);
                    if (out_valid && out_ready) out_acc++;
                    @(negedge clk_b);
                    waited++;
                end
                out_ready = 1'b0;
                if (!out_done) begin
                    $display("[DRV FAIL] txn %0d: timeout esperando OUT_DONE", id);
                    drv_fails++;
                end
                out_finished = 1;
            end
        end
    endtask

    task thread_rst;
        begin
            if (rst_point == 1) begin
                while (in_acc < rst_arg && !in_done) @(posedge clk_a);
                if (!in_done) begin
                    aborted = 1;
                    disable thread_in;
                    disable thread_out;
                    apply_reset(rst_len);
                end
            end else if (rst_point == 2) begin
                while (out_acc < rst_arg && !out_finished) @(posedge clk_b);
                if (!out_finished) begin
                    aborted = 1;
                    disable thread_in;
                    disable thread_out;
                    apply_reset(rst_len);
                end
            end
        end
    endtask

    initial begin
        half_a    = 5;
        half_b    = 5;
        phase_b   = 0;
        rst_n     = 1'b0;
        data_in   = '0;
        in_valid  = 1'b0;
        out_ready = 1'b0;
        done      = 1'b0;
        n_txns    = 0;
        n_aborted = 0;
        drv_fails = 0;
        #1;

        begin : drv_loop
            forever begin
                while ($q_empty(0)) @(negedge clk_a);
                $q_pop(0, id, t_ha, t_hb, t_pb, n_words, data_mode, seed,
                          in_gmin, in_gmax, out_gmin, out_gmax,
                          rst_point, rst_arg, rst_len);
                if (id == -1) disable drv_loop;

                n_txns++;
                half_a  = t_ha;
                half_b  = t_hb;
                phase_b = t_pb;
                $rnd_seed(0, seed);
                $rnd_seed(1, seed ^ 32'h5A5A_A5A5);

                in_acc       = 0;
                out_acc      = 0;
                in_done      = 0;
                out_finished = 0;
                aborted      = 0;

                apply_reset(rst_len);

                fork
                    thread_in();
                    thread_out();
                    thread_rst();
                join

                if (aborted) n_aborted++;
                else begin
                    repeat (10) @(negedge clk_a);
                    repeat (10) @(negedge clk_b);
                end
            end
        end

        // Pulso final de reset para encerrar a ultima transacao no Monitor
        apply_reset(3);
        repeat (5) @(negedge clk_a);
        done = 1'b1;
    end
endmodule

// Eventos na fila 1 (Monitor -> Checker):
//   1 = EV_IN    (IN_VALID && IN_READY em CLK_A)
//   2 = EV_OUT   (OUT_VALID && OUT_READY em CLK_B)
//   3 = EV_END   (reset apos janela silenciosa)
//   4 = EV_ABORT (reset durante atividade)
module tb_monitor #(
    parameter int DATA_W = 16
)(
    input logic              clk_a,
    input logic              clk_b,
    input logic              rst_n,
    input logic [DATA_W-1:0] data_in,
    input logic              in_valid,
    input logic              in_ready,
    input logic [DATA_W-1:0] data_out,
    input logic              out_valid,
    input logic              out_ready,
    input logic              out_done
);
    int idle_a, idle_b, had_activity;

    initial begin
        $q_clear(1);
        idle_a       = 0;
        idle_b       = 0;
        had_activity = 0;
    end

    always @(negedge rst_n) begin
        if (had_activity) begin
            if (idle_a >= 6 && idle_b >= 6)
                $q_push(1, 3, 0); // EV_END
            else
                $q_push(1, 4, 0); // EV_ABORT
        end
        idle_a       = 0;
        idle_b       = 0;
        had_activity = 0;
    end

    always @(posedge clk_a) begin
        if (rst_n) begin
            if (in_valid && in_ready) begin
                $q_push(1, 1, int'(data_in));
                had_activity = 1;
                idle_a       = 0;
            end else if (in_valid) begin
                idle_a       = 0;
                had_activity = 1;
            end else begin
                idle_a++;
            end
        end
    end

    always @(posedge clk_b) begin
        if (rst_n) begin
            if (out_valid && out_ready) begin
                $q_push(1, 2, int'(data_out));
                had_activity = 1;
                idle_b       = 0;
            end else if (out_valid || out_ready || out_done) begin
                idle_b       = 0;
                had_activity = 1;
            end else begin
                idle_b++;
            end
        end
    end
endmodule

module tb_checker #(
    parameter int BLOCK = 16
)(
    input  logic clk_a,
    input  logic done,
    output int   pass_cnt,
    output int   fail_cnt
);
    int ev, val;
    int exp_mem [0:BLOCK-1];
    int n_in, n_out;

    task automatic drain_queue;
        while (!$q_empty(1)) begin
            $q_pop(1, ev, val);
            if (ev == 1) begin
                if (n_in < BLOCK) exp_mem[n_in] = val;
                n_in++;
            end else if (ev == 2) begin
                if (n_out < n_in && n_out < BLOCK) begin
                    if (val !== exp_mem[n_out]) begin
                        $display("[FAIL] t=%0t word[%0d]: DUV=0x%04h != EXP=0x%04h",
                                 $time, n_out, val, exp_mem[n_out]);
                        fail_cnt++;
                    end else begin
                        pass_cnt++;
                    end
                end else begin
                    $display("[FAIL] t=%0t: palavra extra na saida (n_out=%0d, n_in=%0d)",
                             $time, n_out, n_in);
                    fail_cnt++;
                end
                n_out++;
            end else if (ev == 3) begin
                if (n_in != BLOCK || n_out != BLOCK) begin
                    $display("[FAIL] t=%0t: bloco incompleto no END (in=%0d, out=%0d)",
                             $time, n_in, n_out);
                    fail_cnt++;
                end else begin
                    pass_cnt++;
                end
                n_in  = 0;
                n_out = 0;
            end else if (ev == 4) begin
                n_in  = 0;
                n_out = 0;
            end
        end
    endtask

    initial begin
        pass_cnt = 0;
        fail_cnt = 0;
        n_in     = 0;
        n_out    = 0;
        wait (done === 1'b1);
        @(posedge clk_a);
        drain_queue();
    end

    always @(posedge clk_a) drain_queue();
endmodule

module tb_top;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    int   half_a, half_b, phase_b;
    logic clk_a = 1'b0;
    logic clk_b = 1'b0;

    always #(half_a) clk_a = ~clk_a;
    initial begin
        #1;
        if (phase_b > 0) #(phase_b);
        forever #(half_b) clk_b = ~clk_b;
    end

    logic              rst_n;
    logic [DATA_W-1:0] data_in;
    logic              in_valid, in_ready;
    logic              rx_done, out_valid, out_ready, out_done;
    logic [DATA_W-1:0] data_out;
    logic              drv_done;
    int                n_txns, n_aborted, drv_fails, pass_cnt, fail_cnt;

    tb_generator u_gen ();

    tb_driver #(.DATA_W(DATA_W), .BLOCK(DEPTH)) u_drv (
        .clk_a(clk_a), .clk_b(clk_b),
        .half_a(half_a), .half_b(half_b), .phase_b(phase_b),
        .rst_n(rst_n), .data_in(data_in), .in_valid(in_valid), .in_ready(in_ready),
        .rx_done(rx_done), .out_valid(out_valid), .out_ready(out_ready), .out_done(out_done),
        .done(drv_done), .n_txns(n_txns), .n_aborted(n_aborted), .drv_fails(drv_fails)
    );

    top #(.DATA_W(DATA_W), .DEPTH(DEPTH), .ADDR_W(ADDR_W)) duv (
        .CLK_A     (clk_a),
        .CLK_B     (clk_b),
        .RST_N     (rst_n),
        .DATA_IN   (data_in),
        .IN_VALID  (in_valid),
        .IN_READY  (in_ready),
        .RX_DONE   (rx_done),
        .DATA_OUT  (data_out),
        .OUT_VALID (out_valid),
        .OUT_READY (out_ready),
        .OUT_DONE  (out_done)
    );

    tb_monitor #(.DATA_W(DATA_W)) u_mon (
        .clk_a(clk_a), .clk_b(clk_b), .rst_n(rst_n),
        .data_in(data_in), .in_valid(in_valid), .in_ready(in_ready),
        .data_out(data_out), .out_valid(out_valid), .out_ready(out_ready), .out_done(out_done)
    );

    tb_checker #(.BLOCK(DEPTH)) u_chk (
        .clk_a(clk_a), .done(drv_done), .pass_cnt(pass_cnt), .fail_cnt(fail_cnt)
    );

    int total_fail;

    initial begin
        $dumpfile("SIM/tb_top/tb_top.vcd");
        $dumpvars(0, tb_top);
        wait (drv_done === 1'b1);
        repeat (3) @(posedge clk_a);
        total_fail = fail_cnt + drv_fails;
        $display("Transacoes: %0d (%0d abortadas por reset)", n_txns, n_aborted);
        $display("Driver: %0d falhas", drv_fails);
        $display("Resumo TOP: PASS=%0d, FAIL=%0d", pass_cnt, total_fail);
        if (total_fail == 0) $display("TESTBENCH PASSED");
        else                 $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
