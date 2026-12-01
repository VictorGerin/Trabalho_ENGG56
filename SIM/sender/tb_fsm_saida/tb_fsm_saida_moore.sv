`timescale 1ns / 1ps

// =========================================================================
// Testbench da FSM de Saida do Sender (fsm_saida_moore)
// Arquitetura: Generator (C/VPI) -> fila 0 -> Driver -> DUV -> Monitor -> fila 1 -> Checker (C/VPI)
// =========================================================================

// 1. GENERATOR: casos dirigidos + aleatorios em C (gen_fsm_saida.c)
module tb_generator;
    int id, n_words, rmin, rmax, fmin, fmax, spur, rlen, rmid, seed;
    int n_rand, base_seed, total;

    initial begin
        n_rand    = 100;
        base_seed = 32'h00C0FFEE;
        void'($value$plusargs("NRAND=%d", n_rand));
        void'($value$plusargs("SEED=%d", base_seed));

        $gen_fsm_saida_init(n_rand, base_seed);
        total = 0;
        do begin
            $gen_fsm_saida_next(id, n_words, rmin, rmax, fmin, fmax, spur, rlen, rmid, seed);
            $q_push(0, id, n_words, rmin, rmax, fmin, fmax, spur, rlen, rmid, seed);
            if (id != -1) total++;
        end while (id != -1);
        $display("Total: %0d transacoes\n", total);
    end
endmodule

// 2. DRIVER: executa cada descritor como uma transacao completa
module tb_driver #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    output logic              rst_n,
    input  logic              out_req,
    input  logic [DATA_W-1:0] out_data,
    output logic              out_ack_sync,
    output logic [ADDR_W:0]   count,
    output logic [DATA_W-1:0] bram_rd_data,
    input  logic              dec,
    input  logic              rd_en,
    output logic              done,
    output int                tx_total,
    output int                tx_aborted
);
    int id, n_words, rmin, rmax, fmin, fmax, spur, rlen, rmid, seed;
    int hs, d_rise, d_fall, rd_idx, waited, aborted;
    int rst_target;

    task automatic apply_reset(input int len);
        @(negedge clk);
        out_ack_sync = 1'b0;
        count   = '0;
        rst_n   = 1'b0;
        if (len == 0) begin
            #1;
            rst_n = 1'b1;
        end else begin
            repeat (len) @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    initial begin
        rst_n        = 1'b0;
        out_ack_sync = 1'b0;
        count        = '0;
        bram_rd_data = '0;
        done         = 1'b0;
        tx_total     = 0;
        tx_aborted   = 0;

        repeat (2) @(negedge clk);

        begin : drv_loop
            forever begin
                while ($q_empty(0)) @(negedge clk);
                $q_pop(0, id, n_words, rmin, rmax, fmin, fmax, spur, rlen, rmid, seed);

                if (id == -1) begin
                    @(negedge clk);
                    out_ack_sync = 1'b0;
                    count   = '0;
                    repeat (4) @(negedge clk);
                    done = 1'b1;
                    disable drv_loop;
                end

                tx_total++;
                $rnd_seed(0, seed);
                apply_reset(rlen);

                // ACK falso em RD_IDLE com count=0
                if (spur > 0) begin
                    @(negedge clk);
                    out_ack_sync = 1'b1;
                    repeat (spur) @(negedge clk);
                    out_ack_sync = 1'b0;
                    @(negedge clk);
                end

                // Carrega palavras disponiveis na fila simulada
                @(negedge clk);
                rd_idx       = 0;
                count        = (ADDR_W+1)'(n_words);
                bram_rd_data = 16'(id * 256 + rd_idx);
                aborted      = 0;
                rst_target   = (rmid > 0 && n_words > 1) ? $rnd_range(0, 0, n_words - 1) : 0;

                // Executa os handshakes de 4 fases
                begin : tx_body
                    for (hs = 0; hs < n_words; hs++) begin
                        // Espera REQ subir (com limite de ciclos)
                        waited = 0;
                        do begin
                            @(negedge clk);
                            waited++;
                        end while (!out_req && waited < 50);

                        // Apos REQ subir, a palavra atual ja foi carregada; prepara proxima
                        rd_idx++;
                        bram_rd_data = 16'(id * 256 + rd_idx);

                        // Atraso para subir ACK
                        d_rise = $rnd_range(0, rmin, rmax);
                        if (rmid == 1 && hs == rst_target) begin
                            if (d_rise > 0) @(negedge clk);
                            tx_aborted++;
                            aborted = 1;
                            apply_reset(rlen);
                            disable tx_body;
                        end
                        if (d_rise > 0) repeat (d_rise) @(negedge clk);

                        // Fase 2: sobe ACK; na proxima borda de subida, dec=1
                        out_ack_sync = 1'b1;
                        @(posedge clk);
                        @(negedge clk);
                        if (count > 0) count = count - 1'b1;

                        // Atraso para baixar ACK (em RD_WAIT_ACK_LOW)
                        d_fall = $rnd_range(0, fmin, fmax);
                        if (rmid == 2 && hs == rst_target) begin
                            if (d_fall > 0) @(negedge clk);
                            tx_aborted++;
                            aborted = 1;
                            apply_reset(rlen);
                            disable tx_body;
                        end
                        if (d_fall > 0) repeat (d_fall) @(negedge clk);

                        // Fase 4: baixa ACK
                        out_ack_sync = 1'b0;
                    end
                end

                if (!aborted) repeat (4) @(negedge clk);
            end
        end
    end
endmodule

// 3. MONITOR: observa apenas os pinos e envia amostras para a fila 1
module tb_monitor #(
    parameter int DATA_W = 16,
    parameter int ADDR_W = 4
)(
    input logic              clk,
    input logic              rst_n,
    input logic              out_req,
    input logic [DATA_W-1:0] out_data,
    input logic              out_ack_sync,
    input logic [ADDR_W:0]   count,
    input logic [DATA_W-1:0] bram_rd_data,
    input logic              dec,
    input logic              rd_en
);
    always @(posedge clk) begin
        $q_push(1, int'(rst_n), int'(out_ack_sync), int'(count), int'(bram_rd_data),
                   int'(out_req), int'(dec), int'(rd_en), int'(out_data));
    end

    always @(negedge rst_n) begin
        #0.1;
        $q_push(1, 0, int'(out_ack_sync), int'(count), int'(bram_rd_data),
                   int'(out_req), int'(dec), int'(rd_en), int'(out_data));
    end
endmodule

// 4. CHECKER: compara cada amostra com o modelo de referencia em C ($golden_saida)
module tb_checker(
    input  logic clk,
    input  logic done,
    output int   pass_cnt,
    output int   fail_cnt,
    output logic finished
);
    int s_rst_n, s_ack, s_cnt, s_bram, s_req, s_dec, s_rd_en, s_data;
    int exp_req, exp_dec, exp_rd_en, exp_data;

    task automatic drain_queue();
        while (!$q_empty(1)) begin
            $q_pop(1, s_rst_n, s_ack, s_cnt, s_bram, s_req, s_dec, s_rd_en, s_data);
            $golden_saida(s_rst_n, s_ack, s_cnt, s_bram,
                          exp_req, exp_dec, exp_rd_en, exp_data);

            if (s_req !== exp_req || s_dec !== exp_dec ||
                s_rd_en !== exp_rd_en || s_data !== exp_data) begin
                $display("[FAIL] t=%0t rst_n=%0d ack=%0d cnt=%0d | DUV(req=%0d dec=%0d rd=%0d d=0x%04h) != EXP(req=%0d dec=%0d rd=%0d d=0x%04h)",
                         $time, s_rst_n, s_ack, s_cnt,
                         s_req, s_dec, s_rd_en, s_data,
                         exp_req, exp_dec, exp_rd_en, exp_data);
                fail_cnt++;
            end else begin
                pass_cnt++;
            end
        end
    endtask

    initial begin
        pass_cnt = 0;
        fail_cnt = 0;
        finished = 1'b0;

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
module tb_fsm_saida_moore;
    localparam int DATA_W = 16;
    localparam int ADDR_W = 4;

    logic clk = 1'b0;
    always #5 clk = ~clk;

    logic              rst_n;
    logic              out_req;
    logic [DATA_W-1:0] out_data;
    logic              out_ack_sync;
    logic [ADDR_W:0]   count;
    logic [DATA_W-1:0] bram_rd_data;
    logic              dec, rd_en;
    logic              drv_done, chk_done;
    int                tx_total, tx_aborted, pass_cnt, fail_cnt;

    tb_generator u_gen();

    tb_driver #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_drv (
        .clk(clk), .rst_n(rst_n), .out_req(out_req), .out_data(out_data), .out_ack_sync(out_ack_sync),
        .count(count), .bram_rd_data(bram_rd_data),
        .dec(dec), .rd_en(rd_en), .done(drv_done),
        .tx_total(tx_total), .tx_aborted(tx_aborted)
    );

    fsm_saida_moore #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) dut (
        .clk(clk), .rst_n(rst_n),
        .out_req(out_req), .out_data(out_data), .out_ack_sync(out_ack_sync),
        .count(count), .bram_rd_data(bram_rd_data),
        .dec(dec), .rd_en(rd_en)
    );

    tb_monitor #(.DATA_W(DATA_W), .ADDR_W(ADDR_W)) u_mon (
        .clk(clk), .rst_n(rst_n), .out_req(out_req), .out_data(out_data), .out_ack_sync(out_ack_sync),
        .count(count), .bram_rd_data(bram_rd_data),
        .dec(dec), .rd_en(rd_en)
    );

    tb_checker u_chk (
        .clk(clk), .done(drv_done),
        .pass_cnt(pass_cnt), .fail_cnt(fail_cnt), .finished(chk_done)
    );

    initial begin
        $dumpfile("SIM/sender/tb_fsm_saida/tb_fsm_saida_moore.vcd");
        $dumpvars(0, tb_fsm_saida_moore);

        wait (chk_done);
        $display("Transacoes: %0d (%0d abortadas por reset)", tx_total, tx_aborted);
        $display("Resumo FSM Saida: PASS=%0d, FAIL=%0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("TESTBENCH PASSED");
        else               $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
