`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: orquestra os 6 cenários de clock e gera transações
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic              clk_a,
    input  logic              clk_b,
    input  logic              drv_ready,
    input  logic              in_ready,
    input  logic              rx_done,
    input  logic              out_done,
    output logic              tx_rst_n,
    output logic              tx_in_valid,
    output logic [DATA_W-1:0] tx_in_data,
    output logic              tx_out_ready,
    output real               hp_a,
    output real               hp_b,
    output int                scenario_id,
    output logic              done
);
    task automatic run_scenario(
        input int id,
        input string name,
        input real a_hp,
        input real b_hp,
        input logic [15:0] base_val,
        input int gap_first  = 0,
        input int gap_second = 0
    );
        int i, g, cur_gap;
        scenario_id  = id;
        hp_a         = a_hp;
        hp_b         = b_hp;
        tx_rst_n     = 1'b0;
        tx_in_valid  = 1'b0;
        tx_in_data   = 16'h0000;
        tx_out_ready = 1'b0;
        repeat (4) @(posedge clk_a);
        repeat (4) @(posedge clk_b);
        tx_rst_n = 1'b1;
        repeat (3) @(posedge clk_a);
        repeat (3) @(posedge clk_b);

        // Envia 16 palavras no domínio clk_a
        for (i = 0; i < 16; i++) begin
            cur_gap = (i < 6) ? gap_first : gap_second;
            for (g = 0; g < cur_gap; g++) begin
                @(negedge clk_a);
                tx_in_valid = 1'b0;
                @(posedge clk_a);
            end
            @(negedge clk_a);
            tx_in_valid = 1'b1;
            tx_in_data  = base_val + i[15:0];
            @(posedge clk_a);
            while (!in_ready) @(posedge clk_a);
        end
        @(negedge clk_a);
        tx_in_valid = 1'b0;
        tx_in_data  = 16'h0000;

        // Aguarda rx_done no domínio clk_b
        begin : wait_rx_blk
            int tmo;
            tmo = 0;
            while (!rx_done && tmo < 2000) begin
                @(posedge clk_b);
                tmo++;
            end
            if (!rx_done) $display("[TIMEOUT rx_done] %s em t=%0t", name, $time);
        end

        // Consome 16 palavras no domínio clk_b
        @(negedge clk_b);
        tx_out_ready = 1'b1;
        begin : wait_out_blk
            int tmo;
            tmo = 0;
            while (!out_done && tmo < 200) begin
                @(posedge clk_b);
                tmo++;
            end
            if (!out_done) $display("[TIMEOUT out_done] %s em t=%0t", name, $time);
        end

        @(negedge clk_b);
        tx_out_ready = 1'b0;
        repeat (2) @(posedge clk_b);
        $display("[CENARIO] %-32s | concluido", name);
    endtask

    initial begin
        done         = 1'b0;
        hp_a         = 5.0;
        hp_b         = 5.0;
        tx_rst_n     = 1'b0;
        tx_in_valid  = 1'b0;
        tx_in_data   = 16'h0000;
        tx_out_ready = 1'b0;
        scenario_id  = 0;

        wait (drv_ready);

        run_scenario(1, "1. Iguais em fase (10ns/10ns)",   5.0,  5.0, 16'hA000);
        #2.5;
        run_scenario(2, "2. Iguais defasados (10ns/10ns)", 5.0,  5.0, 16'hB000);
        run_scenario(3, "3. A > B (10ns vs 16ns)",         5.0,  8.0, 16'hC000);
        run_scenario(4, "4. B > A (16ns vs 10ns)",         8.0,  5.0, 16'hD000);
        run_scenario(5, "5a. A >> B (6ns vs 40ns)",        3.0, 20.0, 16'hE000);
        run_scenario(6, "5b. B >> A (40ns vs 6ns)",       20.0,  3.0, 16'hF000);
        run_scenario(7, "6. valid lento (gap=8)",          5.0,  5.0, 16'h1000, 8, 8);
        run_scenario(8, "7. rajada + queda (gap=0->8)",    5.0,  5.0, 16'h2000, 0, 8);

        done = 1'b1;
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: converte transações do Generator para os barramentos do duv
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16
)(
    input  logic              tx_rst_n,
    input  logic              tx_in_valid,
    input  logic [DATA_W-1:0] tx_in_data,
    input  logic              tx_out_ready,
    output logic              drv_ready,
    output logic              rst_n,
    output valid_ready_m2s_t  valid_ready_in_m2s,
    output rx_out_s2m_t       rx_out_s2m
);
    assign drv_ready         = 1'b1;
    assign rst_n             = tx_rst_n;
    assign valid_ready_in_m2s.valid      = tx_in_valid;
    assign valid_ready_in_m2s.data       = tx_in_data;
    assign rx_out_s2m.out_ready = tx_out_ready;
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os barramentos nos dois domínios de clock
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16
)(
    input  logic              clk_a,
    input  logic              clk_b,
    input  logic              rst_n,
    input  valid_ready_m2s_t  valid_ready_in_m2s,
    input  valid_ready_s2m_t  valid_ready_in_s2m,
    input  rx_out_m2s_t       rx_out_m2s,
    input  rx_out_s2m_t       rx_out_s2m,
    output logic              mon_a_fire,
    output logic              mon_a_rst_n,
    output logic [DATA_W-1:0] mon_in_data,
    output logic              mon_b_fire,
    output logic              mon_b_rst_n,
    output logic [DATA_W-1:0] mon_data_out
);
    always_ff @(posedge clk_a) begin
        mon_a_rst_n <= rst_n;
        mon_a_fire  <= rst_n && valid_ready_in_m2s.valid && valid_ready_in_s2m.ready;
        mon_in_data <= valid_ready_in_m2s.data;
    end

    always_ff @(posedge clk_b) begin
        mon_b_rst_n  <= rst_n;
        mon_b_fire   <= rst_n && rx_out_m2s.out_valid && rx_out_s2m.out_ready;
        mon_data_out <= rx_out_m2s.data_out;
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER: compara dados capturados pelo Monitor com $golden_top
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk_a,
    input  logic              clk_b,
    input  logic              mon_a_fire,
    input  logic              mon_a_rst_n,
    input  logic [DATA_W-1:0] mon_in_data,
    input  logic              mon_b_fire,
    input  logic              mon_b_rst_n,
    input  logic [DATA_W-1:0] mon_data_out
);
    int pass_count = 0;
    int fail_count = 0;

    int exp_data;
    int exp_ok;

    always @(posedge clk_a) begin
        if (!mon_a_rst_n) begin
            $golden_top(0, 0, 0, 0, exp_data, exp_ok);
        end else if (mon_a_fire) begin
            $golden_top(1, 1, mon_in_data, 0, exp_data, exp_ok);
            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Overflow na fila do modelo ouro", $time);
            end
        end
    end

    always @(posedge clk_b) begin
        if (mon_b_rst_n && mon_b_fire) begin
            $golden_top(1, 0, 0, 1, exp_data, exp_ok);
            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Underflow na fila do modelo ouro", $time);
            end else if (mon_data_out === exp_data[DATA_W-1:0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[DATA FAIL] t=%0t | duv=%h EXP=%h",
                         $time, mon_data_out, exp_data[DATA_W-1:0]);
            end
        end
    end

    task automatic report();
        $display("Resumo TOP: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0 && pass_count == 128)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");
    endtask
endmodule

// -----------------------------------------------------------------------------
// 5. TOP: Generator -> Driver -> duv (Sender + Receiver) -> Monitor -> Checker
// -----------------------------------------------------------------------------
module tb_top;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk_a;
    logic clk_b;
    logic rst_n;

    real hp_a, hp_b;
    int  scenario_id;
    logic drv_ready, gen_done;
    logic tx_rst_n, tx_in_valid, tx_out_ready;
    logic [DATA_W-1:0] tx_in_data;

    valid_ready_m2s_t valid_ready_in_m2s;
    valid_ready_s2m_t valid_ready_in_s2m;
    req_ack_m2s_t     req_ack_link_m2s;
    req_ack_s2m_t     req_ack_link_s2m;
    rx_out_m2s_t      rx_out_m2s;
    rx_out_s2m_t      rx_out_s2m;

    logic              mon_a_fire, mon_a_rst_n;
    logic [DATA_W-1:0] mon_in_data;
    logic              mon_b_fire, mon_b_rst_n;
    logic [DATA_W-1:0] mon_data_out;

    initial begin
        clk_a = 1'b0;
        forever #(hp_a) clk_a = ~clk_a;
    end

    initial begin
        clk_b = 1'b0;
        forever #(hp_b) clk_b = ~clk_b;
    end

    tb_generator #(.DATA_W(DATA_W)) u_generator (
        .clk_a        (clk_a),
        .clk_b        (clk_b),
        .drv_ready    (drv_ready),
        .in_ready     (valid_ready_in_s2m.ready),
        .rx_done      (rx_out_m2s.rx_done),
        .out_done     (rx_out_m2s.out_done),
        .tx_rst_n     (tx_rst_n),
        .tx_in_valid  (tx_in_valid),
        .tx_in_data   (tx_in_data),
        .tx_out_ready (tx_out_ready),
        .hp_a         (hp_a),
        .hp_b         (hp_b),
        .scenario_id  (scenario_id),
        .done         (gen_done)
    );

    tb_driver #(.DATA_W(DATA_W)) u_driver (.*);

    top #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_duv (
        .clk_a              (clk_a),
        .clk_b              (clk_b),
        .rst_n              (rst_n),
        .valid_ready_in_m2s (valid_ready_in_m2s),
        .valid_ready_in_s2m (valid_ready_in_s2m),
        .rx_out_m2s         (rx_out_m2s),
        .rx_out_s2m         (rx_out_s2m)
    );

    tb_monitor #(.DATA_W(DATA_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_top.vcd");
        $dumpvars(0, tb_top);

        wait (gen_done);
        repeat (4) @(posedge clk_b);
        u_checker.report();
        $finish;
    end
endmodule
