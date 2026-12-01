`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: enfileira 16 transações na fila VPI (id=0) e solicita consumo
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic clk,
    input  logic rst_n,
    input  logic drv_idle,
    input  logic out_done,
    output logic done
);
    initial begin
        done = 1'b0;
        $q_clear(0);
        wait (rst_n === 1'b1);
        @(posedge clk);

        // Cenário 1: envia 16 palavras a partir de 0xB000 (consume=0)
        $q_push(0, 16'hB000, 16, 0);
        while (!$q_empty(0) || !drv_idle) @(posedge clk);

        // Cenário 2: habilita consumo na saída (count=0, consume=1)
        $q_push(0, 16'h0000, 0, 1);
        wait (out_done === 1'b1);
        done = 1'b1;
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: consome transações da fila VPI (id=0) e executa REQ/ACK e VALID/READY
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_ack,
    input  logic              rx_done,
    input  logic              out_done,
    output logic              drv_idle,
    output req_ack_m2s_t      req_ack_in_m2s,
    output rx_out_s2m_t       rx_out_s2m
);
    typedef enum logic [1:0] {
        DRV_IDLE     = 2'd0,
        DRV_WAIT_ACK = 2'd1,
        DRV_WAIT_LOW = 2'd2
    } drv_state_t;

    drv_state_t state;
    int pop_base, pop_cnt, pop_consume;
    int rem_cnt;
    logic consume_en;
    logic [DATA_W-1:0] cur_base;

    assign drv_idle = rst_n && (state == DRV_IDLE) && (rem_cnt == 0);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state                <= DRV_IDLE;
            req_ack_in_m2s       <= '0;
            rx_out_s2m.out_ready <= 1'b0;
            rem_cnt              <= 0;
            consume_en           <= 1'b0;
            cur_base             <= '0;
        end else begin
            // Protocolo REQ/ACK (4 fases) na entrada
            case (state)
                DRV_IDLE: begin
                    if (rem_cnt > 0) begin
                        req_ack_in_m2s.req  <= 1'b1;
                        req_ack_in_m2s.data <= cur_base;
                        cur_base            <= cur_base + 1'b1;
                        rem_cnt             <= rem_cnt - 1;
                        state               <= DRV_WAIT_ACK;
                    end else if (!$q_empty(0)) begin
                        $q_pop(0, pop_base, pop_cnt, pop_consume);
                        consume_en <= pop_consume[0];
                        if (pop_cnt > 0) begin
                            req_ack_in_m2s.req  <= 1'b1;
                            req_ack_in_m2s.data <= pop_base[DATA_W-1:0];
                            cur_base            <= pop_base[DATA_W-1:0] + 1'b1;
                            rem_cnt             <= pop_cnt - 1;
                            state               <= DRV_WAIT_ACK;
                        end
                    end
                end
                DRV_WAIT_ACK: begin
                    if (in_ack) begin
                        req_ack_in_m2s.req <= 1'b0;
                        state              <= DRV_WAIT_LOW;
                    end
                end
                DRV_WAIT_LOW: begin
                    if (!in_ack) begin
                        state <= DRV_IDLE;
                    end
                end
                default: state <= DRV_IDLE;
            endcase

            // Protocolo de consumo na saída
            if (consume_en && rx_done && !out_done) begin
                rx_out_s2m.out_ready <= 1'b1;
            end else if (out_done || !consume_en) begin
                rx_out_s2m.out_ready <= 1'b0;
            end
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os pinos e enfileira na fila VPI (id=1)
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  req_ack_m2s_t      req_ack_in_m2s,
    input  req_ack_s2m_t      req_ack_in_s2m,
    input  rx_out_m2s_t       rx_out_m2s,
    input  rx_out_s2m_t       rx_out_s2m
);
    initial $q_clear(1);

    always @(posedge clk) begin
        $q_push(1, rst_n, req_ack_in_s2m.ack, req_ack_in_m2s.data,
                rx_out_m2s.out_valid, rx_out_s2m.out_ready, rx_out_m2s.data_out);
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER: consome da fila VPI (id=1) e compara com $golden_receiver
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk
);
    int pass_count = 0;
    int fail_count = 0;
    logic prev_ack = 1'b0;

    int exp_data;
    int exp_ok;
    int m_rst_n, m_in_ack, m_in_data, m_out_valid, m_out_ready, m_data_out;

    always @(posedge clk) begin
        while (!$q_empty(1)) begin
            logic in_fire;
            logic out_fire;
            $q_pop(1, m_rst_n, m_in_ack, m_in_data, m_out_valid, m_out_ready, m_data_out);
            in_fire  = m_rst_n[0] && m_in_ack[0] && !prev_ack;
            out_fire = m_rst_n[0] && m_out_valid[0] && m_out_ready[0];
            prev_ack <= m_rst_n[0] ? m_in_ack[0] : 1'b0;

            $golden_receiver(m_rst_n[0], in_fire, m_in_data[DATA_W-1:0], out_fire, exp_data, exp_ok);

            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Erro na fila do modelo ouro", $time);
            end else if (out_fire) begin
                if (m_data_out[DATA_W-1:0] === exp_data[DATA_W-1:0]) begin
                    pass_count++;
                end else begin
                    fail_count++;
                    $display("[DATA FAIL] t=%0t | duv=%h EXP=%h", $time, m_data_out[DATA_W-1:0], exp_data[DATA_W-1:0]);
                end
            end
        end
    end

    task automatic report();
        $display("Resumo Receiver: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0 && pass_count == 16)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");
    endtask
endmodule

// -----------------------------------------------------------------------------
// 5. TOP
// -----------------------------------------------------------------------------
module tb_receiver;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_idle;
    logic              tx_consume;
    logic              gen_done;

    req_ack_m2s_t      req_ack_in_m2s;
    req_ack_s2m_t      req_ack_in_s2m;
    rx_out_m2s_t       rx_out_m2s;
    rx_out_s2m_t       rx_out_s2m;

    logic              mon_valid;
    logic              mon_rst_n;
    logic              mon_in_ack;
    logic [DATA_W-1:0] mon_in_data;
    logic              mon_out_valid;
    logic              mon_out_ready;
    logic [DATA_W-1:0] mon_data_out;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.DATA_W(DATA_W)) u_generator (
        .clk        (clk),
        .rst_n      (rst_n),
        .drv_idle   (drv_idle),
        .out_done   (rx_out_m2s.out_done),
        .done       (gen_done)
    );

    tb_driver #(.DATA_W(DATA_W)) u_driver (
        .clk            (clk),
        .rst_n          (rst_n),
        .in_ack         (req_ack_in_s2m.ack),
        .rx_done        (rx_out_m2s.rx_done),
        .out_done       (rx_out_m2s.out_done),
        .drv_idle       (drv_idle),
        .req_ack_in_m2s (req_ack_in_m2s),
        .rx_out_s2m     (rx_out_s2m)
    );

    receiver #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) duv (.*);

    tb_monitor #(.DATA_W(DATA_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/receiver/tb_receiver/tb_receiver.vcd");
        $dumpvars(0, tb_receiver);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        wait (gen_done);
        repeat (4) @(posedge clk);
        u_checker.report();
        $finish;
    end
endmodule
