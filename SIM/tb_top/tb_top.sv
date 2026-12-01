`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: orquestra os cenários e enfileira transações na fila VPI (id=0)
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic clk_a,
    input  logic clk_b,
    input  logic drv_idle,
    input  logic drv_consume_done,
    output logic tx_rst_n,
    output real  hp_a,
    output real  hp_b,
    output int   scenario_id,
    output logic done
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
        scenario_id = id;
        hp_a        = a_hp;
        hp_b        = b_hp;
        tx_rst_n    = 1'b0;
        $q_clear(0);
        $q_clear(3);
        repeat (4) @(posedge clk_a);
        repeat (4) @(posedge clk_b);
        tx_rst_n = 1'b1;
        repeat (3) @(posedge clk_a);
        repeat (3) @(posedge clk_b);

        // Enfileira 1 descritor de cenário na fila VPI (id=0): (base, count, gap1, gap2, split)
        $q_push(0, base_val, 16, gap_first, gap_second, 6);
        while (!$q_empty(0) || !drv_idle) @(posedge clk_a);

        // Solicita ao Driver (domínio clk_b) o consumo das 16 palavras via fila VPI (id=3)
        $q_push(3, 1);
        wait (drv_consume_done === 1'b1);

        repeat (2) @(posedge clk_b);
        $display("[CENARIO] %-32s | concluido", name);
    endtask

    initial begin
        done        = 1'b0;
        hp_a        = 5.0;
        hp_b        = 5.0;
        tx_rst_n    = 1'b0;
        scenario_id = 0;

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
// 2. DRIVER: consome da fila VPI (id=0) e executa VALID/READY e rx_out nos pinos
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16
)(
    input  logic              clk_a,
    input  logic              clk_b,
    input  logic              tx_rst_n,
    input  valid_ready_s2m_t  valid_ready_in_s2m,
    input  rx_out_m2s_t       rx_out_m2s,
    output logic              drv_idle,
    output logic              drv_consume_done,
    output logic              rst_n,
    output valid_ready_m2s_t  valid_ready_in_m2s,
    output rx_out_s2m_t       rx_out_s2m
);
    assign rst_n = tx_rst_n;

    // Domínio clk_a: consome descritor de cenário da fila VPI e executa protocolo VALID/READY
    int g, w, cur_gap;
    int pop_base, pop_cnt, pop_gap1, pop_gap2, pop_split;
    always begin : drv_a_blk
        valid_ready_in_m2s = '0;
        drv_idle           = 1'b0;
        wait (tx_rst_n === 1'b1);
        drv_idle = 1'b1;
        while (tx_rst_n === 1'b1) begin
            @(negedge clk_a);
            if (!tx_rst_n) disable drv_a_blk;
            if (!$q_empty(0)) begin
                drv_idle = 1'b0;
                $q_pop(0, pop_base, pop_cnt, pop_gap1, pop_gap2, pop_split);
                for (w = 0; w < pop_cnt; w++) begin
                    if (!tx_rst_n) disable drv_a_blk;
                    cur_gap = (w < pop_split) ? pop_gap1 : pop_gap2;
                    for (g = 0; g < cur_gap; g++) begin
                        valid_ready_in_m2s.valid = 1'b0;
                        @(posedge clk_a);
                        if (!tx_rst_n) disable drv_a_blk;
                        @(negedge clk_a);
                    end
                    if (!tx_rst_n) disable drv_a_blk;
                    valid_ready_in_m2s.valid = 1'b1;
                    valid_ready_in_m2s.data  = pop_base[DATA_W-1:0] + w[DATA_W-1:0];
                    @(posedge clk_a);
                    while (tx_rst_n && !valid_ready_in_s2m.ready) @(posedge clk_a);
                    @(negedge clk_a);
                    valid_ready_in_m2s.valid = 1'b0;
                    valid_ready_in_m2s.data  = '0;
                end
                drv_idle = 1'b1;
            end else begin
                valid_ready_in_m2s.valid = 1'b0;
                valid_ready_in_m2s.data  = '0;
                drv_idle                 = 1'b1;
                @(posedge clk_a);
            end
        end
    end

    // Domínio clk_b: aguarda pedido na fila VPI (id=3), espera rx_done e consome 16 palavras
    int pop_consume, tmo;
    always begin : drv_b_blk
        rx_out_s2m       = '0;
        drv_consume_done = 1'b0;
        wait (tx_rst_n === 1'b1);
        while (tx_rst_n === 1'b1) begin
            @(posedge clk_b);
            if (!tx_rst_n) disable drv_b_blk;
            if (!$q_empty(3)) begin
                $q_pop(3, pop_consume);
                drv_consume_done = 1'b0;
                tmo = 0;
                while (tx_rst_n && !rx_out_m2s.rx_done && tmo < 2000) begin
                    @(posedge clk_b);
                    tmo++;
                end
                if (!rx_out_m2s.rx_done && tx_rst_n)
                    $display("[TIMEOUT rx_done] em t=%0t", $time);

                @(negedge clk_b);
                rx_out_s2m.out_ready = 1'b1;
                tmo = 0;
                while (tx_rst_n && !rx_out_m2s.out_done && tmo < 200) begin
                    @(posedge clk_b);
                    tmo++;
                end
                if (!rx_out_m2s.out_done && tx_rst_n)
                    $display("[TIMEOUT out_done] em t=%0t", $time);

                @(negedge clk_b);
                rx_out_s2m.out_ready = 1'b0;
                drv_consume_done     = 1'b1;
                @(posedge clk_b);
                drv_consume_done     = 1'b0;
            end
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os barramentos e enfileira nas filas VPI (1 e 2)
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
    input  rx_out_s2m_t       rx_out_s2m
);
    initial begin
        $q_clear(1);
        $q_clear(2);
    end

    always @(posedge clk_a) begin
        $q_push(1, rst_n, (rst_n && valid_ready_in_m2s.valid && valid_ready_in_s2m.ready),
                valid_ready_in_m2s.data);
    end

    always @(posedge clk_b) begin
        $q_push(2, rst_n, (rst_n && rx_out_m2s.out_valid && rx_out_s2m.out_ready),
                rx_out_m2s.data_out);
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER: consome das filas VPI (1 e 2) e compara com $golden_top
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk_a,
    input  logic              clk_b
);
    int pass_count = 0;
    int fail_count = 0;

    int exp_data;
    int exp_ok;
    int m_a_rst_n, m_a_fire, m_in_data;
    int m_b_rst_n, m_b_fire, m_data_out;

    always @(posedge clk_a) begin
        while (!$q_empty(1)) begin
            $q_pop(1, m_a_rst_n, m_a_fire, m_in_data);
            if (!m_a_rst_n[0]) begin
                $golden_top(0, 0, 0, 0, exp_data, exp_ok);
            end else if (m_a_fire[0]) begin
                $golden_top(1, 1, m_in_data[DATA_W-1:0], 0, exp_data, exp_ok);
                if (!exp_ok) begin
                    fail_count++;
                    $display("[FAIL] t=%0t | Overflow na fila do modelo ouro", $time);
                end
            end
        end
    end

    always @(posedge clk_b) begin
        while (!$q_empty(2)) begin
            $q_pop(2, m_b_rst_n, m_b_fire, m_data_out);
            if (m_b_rst_n[0] && m_b_fire[0]) begin
                $golden_top(1, 0, 0, 1, exp_data, exp_ok);
                if (!exp_ok) begin
                    fail_count++;
                    $display("[FAIL] t=%0t | Underflow na fila do modelo ouro", $time);
                end else if (m_data_out[DATA_W-1:0] === exp_data[DATA_W-1:0]) begin
                    pass_count++;
                end else begin
                    fail_count++;
                    $display("[DATA FAIL] t=%0t | duv=%h EXP=%h",
                             $time, m_data_out[DATA_W-1:0], exp_data[DATA_W-1:0]);
                end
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
    logic drv_idle, drv_consume_done, gen_done;
    logic tx_rst_n, tx_consume;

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

    tb_generator #(.DATA_W(DATA_W)) u_generator (.done(gen_done), .*);
    tb_driver    #(.DATA_W(DATA_W)) u_driver    (.*);

    top #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_duv (
        .CLK_A     (clk_a),
        .CLK_B     (clk_b),
        .RST_N     (rst_n),
        .DATA_IN   (valid_ready_in_m2s.data),
        .IN_VALID  (valid_ready_in_m2s.valid),
        .IN_READY  (valid_ready_in_s2m.ready),
        .RX_DONE   (rx_out_m2s.rx_done),
        .DATA_OUT  (rx_out_m2s.data_out),
        .OUT_VALID (rx_out_m2s.out_valid),
        .OUT_READY (rx_out_s2m.out_ready),
        .OUT_DONE  (rx_out_m2s.out_done)
    );

    tb_monitor #(.DATA_W(DATA_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_top/tb_top.vcd");
        $dumpvars(0, tb_top);

        wait (gen_done);
        repeat (4) @(posedge clk_b);
        u_checker.report();
        $finish;
    end
endmodule
