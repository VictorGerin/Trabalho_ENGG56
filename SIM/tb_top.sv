`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. CHECKER COMPORTAMENTAL: valida entrada (clk_a) e saída (clk_b) via VPI
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk_a,
    input  logic              clk_b,
    input  logic              rst_n,
    input  logic              in_valid,
    input  logic              in_ready,
    input  logic [DATA_W-1:0] in_data,
    input  logic              out_valid,
    input  logic              out_ready,
    input  logic [DATA_W-1:0] data_out
);
    int pass_count = 0;
    int fail_count = 0;
    int rx_word_idx = 0;

    int exp_data;
    int exp_ok;

    // Captura entrada no domínio clk_a
    always @(posedge clk_a) begin
        if (!rst_n) begin
            $golden_top(0, 0, 0, 0, exp_data, exp_ok);
        end else if (in_valid && in_ready) begin
            $golden_top(1, 1, in_data, 0, exp_data, exp_ok);
            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Overflow na fila do modelo ouro", $time);
            end
        end
    end

    // Captura e valida saída no domínio clk_b
    always @(posedge clk_b) begin
        if (rst_n && out_valid && out_ready) begin
            $golden_top(1, 0, 0, 1, exp_data, exp_ok);
            rx_word_idx++;
            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Underflow na fila do modelo ouro", $time);
            end else if (data_out === exp_data[DATA_W-1:0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[DATA FAIL] idx=%0d t=%0t | DUT=%h EXP=%h",
                         rx_word_idx - 1, $time, data_out, exp_data[DATA_W-1:0]);
            end
        end
    end

    task automatic reset_counts();
        rx_word_idx = 0;
    endtask
endmodule

// -----------------------------------------------------------------------------
// 2. TOP: testa Sender (clk_a) + Receiver (clk_b) em 5 cenários de clock
// -----------------------------------------------------------------------------
module tb_top;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk_a;
    logic clk_b;
    logic rst_n;

    real half_period_a = 5.0; // 100 MHz padrão
    real half_period_b = 5.0;
    real phase_shift_b = 0.0;

    logic              in_valid;
    logic [DATA_W-1:0] in_data;
    logic              out_ready;

    logic              in_ready;
    logic              rx_done;
    logic [DATA_W-1:0] data_out;
    logic              out_valid;
    logic              out_done;

    // Interconexão Sender <-> Receiver
    logic              link_req;
    logic              link_ack;
    logic [DATA_W-1:0] link_data;

    initial begin
        clk_a = 1'b0;
        forever #(half_period_a) clk_a = ~clk_a;
    end

    initial begin
        clk_b = 1'b0;
        if (phase_shift_b > 0.0) #(phase_shift_b);
        forever #(half_period_b) clk_b = ~clk_b;
    end

    sender #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_sender (
        .clk      (clk_a),
        .rst_n    (rst_n),
        .in_valid (in_valid),
        .in_ready (in_ready),
        .in_data  (in_data),
        .out_req  (link_req),
        .out_ack  (link_ack),
        .out_data (link_data)
    );

    receiver #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_receiver (
        .clk       (clk_b),
        .rst_n     (rst_n),
        .in_req    (link_req),
        .in_ack    (link_ack),
        .in_data   (link_data),
        .rx_done   (rx_done),
        .out_ready (out_ready),
        .data_out  (data_out),
        .out_valid (out_valid),
        .out_done  (out_done)
    );

    tb_checker #(.DATA_W(DATA_W)) u_checker (
        .clk_a     (clk_a),
        .clk_b     (clk_b),
        .rst_n     (rst_n),
        .in_valid  (in_valid),
        .in_ready  (in_ready),
        .in_data   (in_data),
        .out_valid (out_valid),
        .out_ready (out_ready),
        .data_out  (data_out)
    );

    task automatic run_scenario(
        input string name,
        input real hp_a,
        input real hp_b,
        input logic [15:0] base_val
    );
        int i;
        half_period_a = hp_a;
        half_period_b = hp_b;

        u_checker.reset_counts();
        rst_n     = 1'b0;
        in_valid  = 1'b0;
        in_data   = 16'h0000;
        out_ready = 1'b0;
        repeat (4) @(posedge clk_a);
        repeat (4) @(posedge clk_b);
        rst_n = 1'b1;

        // Envia 16 palavras no domínio clk_a
        for (i = 0; i < 16; i++) begin
            @(negedge clk_a);
            in_valid = 1'b1;
            in_data  = base_val + i[15:0];
            @(posedge clk_a);
            while (!in_ready) @(posedge clk_a);
        end
        @(negedge clk_a);
        in_valid = 1'b0;
        in_data  = 16'h0000;

        // Aguarda rx_done no domínio clk_b (com timeout)
        begin : wait_rx_blk
            int tmo;
            tmo = 0;
            while (!rx_done && tmo < 2000) begin
                @(posedge clk_b);
                tmo++;
            end
            if (!rx_done)
                $display("[TIMEOUT rx_done] %s em t=%0t", name, $time);
        end

        // Consome 16 palavras no domínio clk_b
        @(negedge clk_b);
        out_ready = 1'b1;
        begin : wait_out_blk
            int tmo;
            tmo = 0;
            while (!out_done && tmo < 200) begin
                @(posedge clk_b);
                tmo++;
            end
            if (!out_done)
                $display("[TIMEOUT out_done] %s em t=%0t", name, $time);
        end

        @(negedge clk_b);
        out_ready = 1'b0;
        repeat (2) @(posedge clk_b);

        $display("[CENARIO] %-32s | recebidas=%0d/16", name, u_checker.rx_word_idx);
        if (u_checker.rx_word_idx != 16) begin
            u_checker.fail_count++;
        end
    endtask

    initial begin
        $dumpfile("SIM/tb_top.vcd");
        $dumpvars(0, tb_top);

        // 1. Iguais em fase (10ns vs 10ns)
        run_scenario("1. Iguais em fase (10ns/10ns)", 5.0, 5.0, 16'hA000);

        // 2. Iguais defasados (força defasagem via espera de meio ciclo)
        #2.5;
        run_scenario("2. Iguais defasados (10ns/10ns)", 5.0, 5.0, 16'hB000);

        // 3. A mais rapido que B (10ns vs 16ns)
        run_scenario("3. A > B (10ns vs 16ns)", 5.0, 8.0, 16'hC000);

        // 4. B mais rapido que A (16ns vs 10ns)
        run_scenario("4. B > A (16ns vs 10ns)", 8.0, 5.0, 16'hD000);

        // 5. Muito mais rapido vs muito mais lento (6ns vs 40ns e 40ns vs 6ns)
        run_scenario("5a. A >> B (6ns vs 40ns)", 3.0, 20.0, 16'hE000);
        run_scenario("5b. B >> A (40ns vs 6ns)", 20.0, 3.0, 16'hF000);

        $display("Resumo TOP: PASS=%0d, FAIL=%0d", u_checker.pass_count, u_checker.fail_count);
        if (u_checker.fail_count == 0 && u_checker.pass_count == 96)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");

        $finish;
    end
endmodule
