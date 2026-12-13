`timescale 1ns / 1ps

// =============================================================================
// Testbench: receiver (Generator C/VPI + 2 filas + Scoreboard + Protocolo)
// =============================================================================

module tb_generator;
    int nrand, seed;
    int f[0:12];

    initial begin
        if (!$value$plusargs("NRAND=%d", nrand)) nrand = 100;
        if (!$value$plusargs("SEED=%d",  seed))  seed  = 12648430;
        $q_clear(0);
        $gen_receiver_init(nrand, seed);
        do begin
            $gen_receiver_next(f[0], f[1], f[2], f[3], f[4], f[5], f[6],
                               f[7], f[8], f[9], f[10], f[11], f[12]);
            $q_push(0, f[0], f[1], f[2], f[3], f[4], f[5], f[6],
                       f[7], f[8], f[9], f[10], f[11], f[12]);
        end while (f[0] != -1);
    end
endmodule

module tb_driver #(
    parameter int DATA_W = 16,
    parameter int BLOCK  = 16
)(
    input  logic              clk,
    output logic              rst_n,
    output logic              in_req,
    output logic [DATA_W-1:0] in_data,
    input  logic              in_ack,
    input  logic              rx_done,
    input  logic              out_valid,
    output logic              out_ready,
    input  logic              out_done,
    output logic              done,
    output int                n_txns,
    output int                n_aborted,
    output int                drv_fails
);
    int id, n_words, data_mode, seed;
    int hi_min, hi_max, lo_min, lo_max, gmin, gmax;
    int rst_point, rst_arg, rst_len;
    int aborted, rx_cnt, out_cnt;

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
            in_req    = 1'b0;
            in_data   = '0;
            out_ready = 1'b0;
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
        in_req    = 1'b0;
        in_data   = '0;
        out_ready = 1'b0;
        done      = 1'b0;
        n_txns    = 0;
        n_aborted = 0;
        drv_fails = 0;
        #1;

        begin : drv_loop
            forever begin
                while ($q_empty(0)) @(negedge clk);
                $q_pop(0, id, n_words, data_mode, seed,
                          hi_min, hi_max, lo_min, lo_max, gmin, gmax,
                          rst_point, rst_arg, rst_len);
                if (id == -1) disable drv_loop;

                n_txns++;
                $rnd_seed(0, seed);
                aborted = 0;
                rx_cnt  = 0;
                out_cnt = 0;

                apply_reset(rst_len);

                begin : tx_body
                    int w, extra, waited, rnd_v, gap;
                    // Fase 1: envia n_words via REQ/ACK de 4 fases
                    for (w = 0; w < n_words; w++) begin
                        extra = $rnd_range(0, lo_min, lo_max);
                        repeat (extra) @(negedge clk);

                        rnd_v = $rnd_u32(0);
                        in_data = gen_word(data_mode, w, rnd_v);
                        in_req  = 1'b1;

                        waited = 0;
                        do begin
                            @(negedge clk);
                            waited++;
                        end while (!in_ack && waited < 20);

                        if (w < BLOCK && !in_ack) begin
                            $display("[DRV FAIL] txn %0d: timeout esperando in_ack (w=%0d)", id, w);
                            drv_fails++;
                            disable tx_body;
                        end

                        extra = $rnd_range(0, hi_min, hi_max);
                        repeat (extra) @(negedge clk);

                        in_req = 1'b0;
                        waited = 0;
                        do begin
                            @(negedge clk);
                            waited++;
                        end while (in_ack && waited < 20);

                        if (w < BLOCK) rx_cnt++;

                        if (rst_point == 1 && rx_cnt == rst_arg) begin
                            aborted = 1;
                            apply_reset(rst_len);
                            disable tx_body;
                        end
                    end

                    // Aguarda rx_done
                    waited = 0;
                    while (!rx_done && waited < 30) begin
                        @(negedge clk);
                        waited++;
                    end
                    if (!rx_done) begin
                        $display("[DRV FAIL] txn %0d: timeout esperando rx_done", id);
                        drv_fails++;
                        disable tx_body;
                    end

                    // Fase 2: drena 16 palavras via VALID/READY com backpressure
                    waited = 0;
                    while (!out_done && waited < 400) begin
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
                        if (out_valid && out_ready) out_cnt++;
                        @(negedge clk);
                        waited++;

                        if (rst_point == 2 && out_cnt == rst_arg) begin
                            aborted = 1;
                            apply_reset(rst_len);
                            disable tx_body;
                        end
                    end
                    out_ready = 1'b0;
                    if (!out_done && !aborted) begin
                        $display("[DRV FAIL] txn %0d: timeout esperando out_done", id);
                        drv_fails++;
                    end
                end

                if (aborted) n_aborted++;
                else repeat (10) @(negedge clk); // janela silenciosa para o Monitor marcar END
            end
        end

        // Pulso final de reset para encerrar a ultima transacao no Monitor
        apply_reset(3);
        repeat (5) @(negedge clk);
        done = 1'b1;
    end
endmodule

// Eventos na fila 1 (Monitor -> Checker):
//   1 = EV_IN    (palavra aceita na subida de in_ack)
//   2 = EV_OUT   (palavra entregue em out_valid && out_ready)
//   3 = EV_END   (fim de bloco: reset apos janela silenciosa)
//   4 = EV_ABORT (reset no meio de atividade)
module tb_monitor #(
    parameter int DATA_W = 16,
    parameter int BLOCK  = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_req,
    input  logic [DATA_W-1:0] in_data,
    input  logic              in_ack,
    input  logic              rx_done,
    input  logic              out_valid,
    input  logic              out_ready,
    input  logic [DATA_W-1:0] data_out,
    input  logic              out_done,
    output int                proto_errs
);
    logic prev_ack;
    int   idle_cyc;
    int   ack_cnt;
    int   had_activity;

    initial begin
        $q_clear(1);
        proto_errs   = 0;
        prev_ack     = 1'b0;
        idle_cyc     = 0;
        ack_cnt      = 0;
        had_activity = 0;
    end

    always @(negedge rst_n) begin
        if (had_activity) begin
            if (idle_cyc >= 6)
                $q_push(1, 3, 0); // EV_END
            else
                $q_push(1, 4, 0); // EV_ABORT
        end
        prev_ack     = 1'b0;
        idle_cyc     = 0;
        ack_cnt      = 0;
        had_activity = 0;
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            prev_ack <= 1'b0;
        end else begin
            // Subida de in_ack = palavra capturada pelo receiver
            if (in_ack && !prev_ack) begin
                had_activity = 1;
                ack_cnt++;
                if (ack_cnt > BLOCK) begin
                    $display("[PROTO ERR] t=%0t: mais de %0d in_acks no mesmo reset", $time, BLOCK);
                    proto_errs++;
                end
                $q_push(1, 1, int'(in_data));
            end

            // Saida VALID && READY
            if (out_valid && out_ready) begin
                had_activity = 1;
                $q_push(1, 2, int'(data_out));
            end

            // Atividade no barramento
            if (in_req || in_ack || out_valid || out_ready || out_done) begin
                idle_cyc = 0;
                had_activity = 1;
            end else begin
                idle_cyc++;
            end

            prev_ack <= in_ack;
        end
    end
endmodule

module tb_checker #(
    parameter int BLOCK = 16
)(
    input  logic clk,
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
                // Abortada por reset: palavras parciais ja foram checadas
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
        @(posedge clk);
        drain_queue();
    end

    always @(posedge clk) drain_queue();
endmodule

module tb_receiver;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk = 1'b0;
    always #5 clk = ~clk;

    logic              rst_n;
    logic              in_req;
    logic [DATA_W-1:0] in_data;
    logic              in_ack;
    logic              rx_done;
    logic [DATA_W-1:0] data_out;
    logic              out_valid;
    logic              out_ready;
    logic              out_done;
    logic              drv_done;
    int                n_txns, n_aborted, drv_fails, proto_errs, pass_cnt, fail_cnt;

    tb_generator u_gen ();

    tb_driver #(.DATA_W(DATA_W), .BLOCK(DEPTH)) u_drv (
        .clk(clk), .rst_n(rst_n), .in_req(in_req), .in_data(in_data),
        .in_ack(in_ack), .rx_done(rx_done), .out_valid(out_valid),
        .out_ready(out_ready), .out_done(out_done), .done(drv_done),
        .n_txns(n_txns), .n_aborted(n_aborted), .drv_fails(drv_fails)
    );

    receiver #(.DATA_W(DATA_W), .DEPTH(DEPTH), .ADDR_W(ADDR_W)) duv (
        .clk(clk), .rst_n(rst_n),
        .rst_n_dp  (rst_n), .in_req(in_req), .in_data(in_data),
        .in_ack(in_ack), .rx_done(rx_done), .data_out(data_out),
        .out_valid(out_valid), .out_ready(out_ready), .out_done(out_done)
    );

    tb_monitor #(.DATA_W(DATA_W), .BLOCK(DEPTH)) u_mon (
        .clk(clk), .rst_n(rst_n), .in_req(in_req), .in_data(in_data),
        .in_ack(in_ack), .rx_done(rx_done), .out_valid(out_valid),
        .out_ready(out_ready), .data_out(data_out), .out_done(out_done),
        .proto_errs(proto_errs)
    );

    tb_checker #(.BLOCK(DEPTH)) u_chk (
        .clk(clk), .done(drv_done), .pass_cnt(pass_cnt), .fail_cnt(fail_cnt)
    );

    int total_fail;

    initial begin
        $dumpfile("SIM/receiver/tb_receiver/tb_receiver.vcd");
        $dumpvars(0, tb_receiver);
        wait (drv_done === 1'b1);
        repeat (3) @(posedge clk);
        total_fail = fail_cnt + proto_errs + drv_fails;
        $display("Transacoes: %0d (%0d abortadas por reset)", n_txns, n_aborted);
        $display("Protocolo: %0d erros | Driver: %0d falhas", proto_errs, drv_fails);
        $display("Resumo Receiver: PASS=%0d, FAIL=%0d", pass_cnt, total_fail);
        if (total_fail == 0) $display("TESTBENCH PASSED");
        else                 $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
