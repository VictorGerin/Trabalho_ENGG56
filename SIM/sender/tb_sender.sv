`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: enfileira transações na fila VPI (id=0) para o Driver
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic clk,
    input  logic rst_n,
    input  logic drv_idle,
    output logic done
);
    initial begin
        done = 1'b0;
        $q_clear(0);
        wait (rst_n === 1'b1);
        @(posedge clk);

        // Cenário 1: 3 palavras sem ACK na saída (acumula na FIFO)
        $q_push(0, 16'h1111, 3, 0, 0);
        while (!$q_empty(0) || !drv_idle) @(posedge clk);

        // Cenário 2: habilita ACK e envia 1 palavra simultaneamente (gap=2)
        $q_push(0, 16'h4444, 1, 2, 1);
        while (!$q_empty(0) || !drv_idle) @(posedge clk);
        repeat (25) @(posedge clk);

        // Cenário 3: completa o bloco com 12 palavras (0xA000..0xA00B) sem ACK -> total 16, ready cai
        $q_push(0, 16'hA000, 12, 0, 0);
        while (!$q_empty(0) || !drv_idle) @(posedge clk);

        // Cenário 4: drena todas as 16 palavras (count=0, ack_en=1)
        $q_push(0, 16'h0000, 0, 0, 1);
        while (!$q_empty(0) || !drv_idle) @(posedge clk);
        repeat (90) @(posedge clk);
        done = 1'b1;
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: consome transações da fila VPI (id=0) e executa VALID/READY e REQ/ACK
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_ready,
    input  logic              out_req,
    output logic              drv_idle,
    output logic              in_valid,
    output logic [DATA_W-1:0] in_data,
    output logic              out_ack
);
    int                gap_cnt;
    logic              pending;
    logic              ack_en_reg;
    logic [DATA_W-1:0] pending_data;
    int                pop_base, pop_cnt, pop_gap, pop_ack_en;
    int                rem_cnt, seq_gap;
    logic [DATA_W-1:0] cur_base;

    assign drv_idle = rst_n && !pending && (rem_cnt == 0) && (!in_valid || in_ready);

    // Protocolo REQ/ACK (4 fases) na saída
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_ack <= 1'b0;
        end else begin
            out_ack <= ack_en_reg ? out_req : 1'b0;
        end
    end

    // Protocolo VALID/READY na entrada (consome descritor de cenário da fila VPI)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_valid     <= 1'b0;
            in_data      <= '0;
            gap_cnt      <= 0;
            pending      <= 1'b0;
            ack_en_reg   <= 1'b0;
            pending_data <= '0;
            rem_cnt      <= 0;
            seq_gap      <= 0;
            cur_base     <= '0;
        end else begin
            if (in_valid && in_ready) begin
                in_valid <= 1'b0;
            end

            if (pending) begin
                if (gap_cnt > 0) begin
                    gap_cnt <= gap_cnt - 1;
                end else begin
                    in_valid <= 1'b1;
                    in_data  <= pending_data;
                    pending  <= 1'b0;
                end
            end else if (rem_cnt > 0 && (!in_valid || in_ready)) begin
                if (seq_gap > 0) begin
                    pending      <= 1'b1;
                    pending_data <= cur_base;
                    gap_cnt      <= seq_gap - 1;
                end else begin
                    in_valid <= 1'b1;
                    in_data  <= cur_base;
                end
                cur_base <= cur_base + 1'b1;
                rem_cnt  <= rem_cnt - 1;
            end else if (!$q_empty(0) && drv_idle) begin
                $q_pop(0, pop_base, pop_cnt, pop_gap, pop_ack_en);
                ack_en_reg <= pop_ack_en[0];
                if (pop_cnt > 0) begin
                    if (pop_gap > 0) begin
                        pending      <= 1'b1;
                        pending_data <= pop_base[DATA_W-1:0];
                        gap_cnt      <= pop_gap - 1;
                    end else begin
                        in_valid <= 1'b1;
                        in_data  <= pop_base[DATA_W-1:0];
                    end
                    cur_base <= pop_base[DATA_W-1:0] + 1'b1;
                    rem_cnt  <= pop_cnt - 1;
                    seq_gap  <= pop_gap;
                end
            end
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os pinos do duv e enfileira na fila VPI (id=1)
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_valid,
    input  logic [DATA_W-1:0] in_data,
    input  logic              out_ack,
    input  logic              in_ready,
    input  logic              out_req,
    input  logic [DATA_W-1:0] out_data
);
    initial $q_clear(1);

    always @(posedge clk) begin
        if (rst_n) begin
            $q_push(1, in_valid, in_data, out_ack, in_ready, out_req, out_data);
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER (Scoreboard): consome da fila VPI (id=1) e compara com $golden_sender
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    output int                pass_count,
    output int                fail_count
);
    int exp_in_ready;
    int exp_out_req;
    int exp_out_data;
    int m_in_valid, m_in_data, m_out_ack, m_in_ready, m_out_req, m_out_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pass_count = 0;
            fail_count = 0;
            $q_clear(1);
            $golden_sender(0, 0, 0, 0, exp_in_ready, exp_out_req, exp_out_data);
        end else begin
            while (!$q_empty(1)) begin
                $q_pop(1, m_in_valid, m_in_data, m_out_ack, m_in_ready, m_out_req, m_out_data);
                $golden_sender(1, m_in_valid, m_in_data, m_out_ack,
                               exp_in_ready, exp_out_req, exp_out_data);
                if (m_in_ready[0]         === exp_in_ready[0] &&
                    m_out_req[0]          === exp_out_req[0] &&
                    m_out_data[DATA_W-1:0] === exp_out_data[DATA_W-1:0]) begin
                    pass_count++;
                end else begin
                    fail_count++;
                    $display("[FAIL] t=%0t in_v=%0b in_d=%h ack=%0b | duv(rdy=%0b req=%0b d=%h) EXP(rdy=%0b req=%0b d=%h)",
                             $time, m_in_valid[0], m_in_data[DATA_W-1:0], m_out_ack[0],
                             m_in_ready[0], m_out_req[0], m_out_data[DATA_W-1:0],
                             exp_in_ready[0], exp_out_req[0], exp_out_data[DATA_W-1:0]);
                end
            end
        end
    end
endmodule

// -----------------------------------------------------------------------------
// TOP DO TESTBENCH
// -----------------------------------------------------------------------------
module tb_sender;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_idle;
    logic              ack_en;
    logic              gen_done;

    logic              in_valid;
    logic [DATA_W-1:0] in_data;
    logic              out_ack;
    logic              in_ready;
    logic              out_req;
    logic [DATA_W-1:0] out_data;

    logic              mon_valid;
    logic              mon_in_valid;
    logic [DATA_W-1:0] mon_in_data;
    logic              mon_out_ack;
    logic              mon_in_ready;
    logic              mon_out_req;
    logic [DATA_W-1:0] mon_out_data;
    int                pass_count;
    int                fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.DATA_W(DATA_W)) u_generator (.done(gen_done), .*);
    tb_driver    #(.DATA_W(DATA_W)) u_driver    (.*);

    valid_ready_m2s_t valid_ready_in_m2s;
    valid_ready_s2m_t valid_ready_in_s2m;
    req_ack_m2s_t     req_ack_out_m2s;
    req_ack_s2m_t     req_ack_out_s2m;

    assign valid_ready_in_m2s.valid = in_valid;
    assign in_ready     = valid_ready_in_s2m.ready;
    assign valid_ready_in_m2s.data  = in_data;
    assign out_req      = req_ack_out_m2s.req;
    assign req_ack_out_s2m.ack  = out_ack;
    assign out_data     = req_ack_out_m2s.data;

    sender #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) duv (
        .clk     (clk),
        .rst_n   (rst_n),
        .valid_ready_in_m2s  (valid_ready_in_m2s),
        .valid_ready_in_s2m  (valid_ready_in_s2m),
        .req_ack_out_m2s (req_ack_out_m2s),
        .req_ack_out_s2m (req_ack_out_s2m)
    );

    tb_monitor #(.DATA_W(DATA_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_sender.vcd");
        $dumpvars(0, tb_sender);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        wait (gen_done);
        repeat (3) @(posedge clk);

        $display("Resumo: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        if (fail_count == 0) begin
            $display("TESTBENCH PASSED");
        end else begin
            $display("TESTBENCH FAILED");
        end
        $finish;
    end
endmodule
