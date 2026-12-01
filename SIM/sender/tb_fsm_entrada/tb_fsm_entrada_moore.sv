`timescale 1ns / 1ps

// =========================================================================
// Testbench da FSM de Entrada do Sender (fsm_entrada_moore)
// Arquitetura: Generator (C/VPI) -> fila 0 -> Driver -> DUV -> Monitor -> fila 1 -> Checker (C/VPI)
// =========================================================================

// 1. GENERATOR: casos dirigidos + aleatorios em C (gen_fsm_entrada.c)
module tb_generator;
    int id, n_words, gmin, gmax, vrst, rlen, rmid, post, seed;
    int n_rand, base_seed, total;

    initial begin
        n_rand    = 100;
        base_seed = 32'h00C0FFEE;
        void'($value$plusargs("NRAND=%d", n_rand));
        void'($value$plusargs("SEED=%d", base_seed));

        $gen_fsm_entrada_init(n_rand, base_seed);
        total = 0;
        do begin
            $gen_fsm_entrada_next(id, n_words, gmin, gmax, vrst, rlen, rmid, post, seed);
            $q_push(0, id, n_words, gmin, gmax, vrst, rlen, rmid, post, seed);
            if (id != -1) total++;
        end while (id != -1);
        $display("Total: %0d transacoes\n", total);
    end
endmodule

// 2. DRIVER: executa cada descritor como uma transacao completa
module tb_driver #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    output logic              rst_n,
    output valid_ready_m2s_t  m2s,
    input  valid_ready_s2m_t  s2m,
    output logic [ADDR_W:0]   next_count,
    output logic              done,
    output int                tx_total,
    output int                tx_aborted
);
    int id, n_words, gmin, gmax, vrst, rlen, rmid, post, seed;
    int w, gap, accepted_cnt;
    logic accepted;

    task automatic apply_reset(input int len, input int hold_valid);
        @(negedge clk);
        m2s.valid = hold_valid ? 1'b1 : 1'b0;
        rst_n     = 1'b0;
        if (len == 0) begin
            #1;
            rst_n = 1'b1;
        end else begin
            repeat (len) @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    initial begin
        rst_n      = 1'b0;
        m2s        = '0;
        next_count = '0;
        done       = 1'b0;
        tx_total   = 0;
        tx_aborted = 0;

        repeat (2) @(negedge clk);

        begin : drv_loop
            forever begin
                while ($q_empty(0)) @(negedge clk);
                $q_pop(0, id, n_words, gmin, gmax, vrst, rlen, rmid, post, seed);

                if (id == -1) begin
                    @(negedge clk);
                    m2s.valid = 1'b0;
                    repeat (4) @(negedge clk);
                    done = 1'b1;
                    disable drv_loop;
                end

                tx_total++;
                $rnd_seed(0, seed);
                apply_reset(rlen, vrst);

                if (vrst) @(negedge clk);

                accepted_cnt = 0;
                for (w = 0; w < n_words; w++) begin
                    if (gmax > 0) begin
                        gap = $rnd_range(0, gmin, gmax);
                        if (gap > 0) begin
                            m2s.valid = 1'b0;
                            repeat (gap) @(negedge clk);
                        end
                    end

                    m2s.valid  = 1'b1;
                    m2s.data   = 16'(id * 256 + w);
                    next_count = (ADDR_W+1)'(w & 31);

                    accepted = s2m.ready;
                    @(posedge clk);
                    if (accepted) accepted_cnt++;

                    if (rmid > 0 && accepted_cnt == rmid) begin
                        tx_aborted++;
                        apply_reset(rlen, 0);
                        w = n_words;
                    end else begin
                        @(negedge clk);
                    end
                end

                m2s.valid = 1'b0;
                if (post > 0) repeat (post) @(negedge clk);
            end
        end
    end
endmodule

// 3. MONITOR: observa apenas os pinos e envia amostras para a fila 1
module tb_monitor #(
    parameter int ADDR_W = 4
)(
    input logic              clk,
    input logic              rst_n,
    input valid_ready_m2s_t  m2s,
    input valid_ready_s2m_t  s2m,
    input logic [ADDR_W:0]   next_count,
    input logic              inc,
    input logic              wr_en
);
    always @(posedge clk) begin
        $q_push(1, int'(rst_n), int'(m2s.valid), int'(next_count),
                   int'(s2m.ready), int'(inc), int'(wr_en));
    end

    always @(negedge rst_n) begin
        #0.1;
        $q_push(1, 0, int'(m2s.valid), int'(next_count),
                   int'(s2m.ready), int'(inc), int'(wr_en));
    end
endmodule

// 4. CHECKER: compara cada amostra com o modelo de referencia em C ($golden_entrada)
module tb_checker(
    input  logic clk,
    input  logic done,
    output int   pass_cnt,
    output int   fail_cnt,
    output logic finished
);
    int s_rst_n, s_valid, s_ncnt, s_ready, s_inc, s_wr_en;
    int exp_ready, exp_inc, exp_wr_en;
    int inc_in_block;

    task automatic drain_queue();
        while (!$q_empty(1)) begin
            $q_pop(1, s_rst_n, s_valid, s_ncnt, s_ready, s_inc, s_wr_en);
            $golden_entrada(s_rst_n, s_valid, s_ncnt, exp_ready, exp_inc, exp_wr_en);

            if (!s_rst_n) inc_in_block = 0;
            else if (s_inc) inc_in_block++;

            if (s_ready !== exp_ready || s_inc !== exp_inc || s_wr_en !== exp_wr_en) begin
                $display("[FAIL] t=%0t rst_n=%0d valid=%0d | DUV(rdy=%0d inc=%0d wr=%0d) != EXP(rdy=%0d inc=%0d wr=%0d)",
                         $time, s_rst_n, s_valid, s_ready, s_inc, s_wr_en,
                         exp_ready, exp_inc, exp_wr_en);
                fail_cnt++;
            end else if (inc_in_block > 16) begin
                $display("[FAIL] t=%0t mais de 16 palavras aceitas no mesmo bloco (%0d)",
                         $time, inc_in_block);
                fail_cnt++;
            end else begin
                pass_cnt++;
            end
        end
    endtask

    initial begin
        pass_cnt     = 0;
        fail_cnt     = 0;
        inc_in_block = 0;
        finished     = 1'b0;

        while (!done) begin
            @(negedge clk);
            drain_queue();
        end
        repeat (2) @(negedge clk);
        drain_queue();
        finished = 1'b1;
    end
endmodule

// 5. TOP DA TESTBENCH
module tb_fsm_entrada_moore;
    localparam int ADDR_W = 4;

    logic clk = 1'b0;
    always #5 clk = ~clk;

    logic              rst_n;
    valid_ready_m2s_t  m2s;
    valid_ready_s2m_t  s2m;
    logic [ADDR_W:0]   next_count;
    logic              inc, wr_en;
    logic              drv_done, chk_done;
    int                tx_total, tx_aborted, pass_cnt, fail_cnt;

    tb_generator u_gen();

    tb_driver #(.ADDR_W(ADDR_W)) u_drv (
        .clk(clk), .rst_n(rst_n), .m2s(m2s), .s2m(s2m),
        .next_count(next_count), .done(drv_done),
        .tx_total(tx_total), .tx_aborted(tx_aborted)
    );

    fsm_entrada_moore #(.ADDR_W(ADDR_W)) dut (
        .clk(clk), .rst_n(rst_n),
        .valid_ready_in_m2s(m2s), .valid_ready_in_s2m(s2m),
        .next_count(next_count), .inc(inc), .wr_en(wr_en)
    );

    tb_monitor #(.ADDR_W(ADDR_W)) u_mon (
        .clk(clk), .rst_n(rst_n), .m2s(m2s), .s2m(s2m),
        .next_count(next_count), .inc(inc), .wr_en(wr_en)
    );

    tb_checker u_chk (
        .clk(clk), .done(drv_done),
        .pass_cnt(pass_cnt), .fail_cnt(fail_cnt), .finished(chk_done)
    );

    initial begin
        $dumpfile("SIM/sender/tb_fsm_entrada/tb_fsm_entrada_moore.vcd");
        $dumpvars(0, tb_fsm_entrada_moore);

        wait (chk_done);
        $display("Transacoes: %0d (%0d abortadas por reset)", tx_total, tx_aborted);
        $display("Resumo FSM Entrada: PASS=%0d, FAIL=%0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("TESTBENCH PASSED");
        else               $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
