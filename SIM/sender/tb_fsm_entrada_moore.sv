`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: gera transações de estímulo para o Driver
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    output logic              tx_valid,
    output logic [ADDR_W:0]   tx_next_count,
    output logic              tx_in_valid,
    output logic              done
);
    int step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step          <= 0;
            tx_valid      <= 1'b0;
            tx_next_count <= '0;
            tx_in_valid   <= 1'b0;
            done          <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            if (step >= 9 && step <= 30) begin
                // Rajada até completar 16 palavras -> WR_DONE e permanência em WR_DONE
                tx_in_valid <= 1'b1; tx_next_count <= 5'd0;
            end else
            case (step)
                // Idle em WR_ACCEPT
                0: begin tx_in_valid <= 1'b0; tx_next_count <= 5'd0;  end
                // Escritas válidas em WR_ACCEPT (count < 16)
                1: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd1;  end
                2: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd5;  end
                3: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd15; end
                // Escritas com next_count variado (não afeta a FSM)
                4: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd16; end
                // Mais escritas
                5: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd16; end
                6: begin tx_in_valid <= 1'b0; tx_next_count <= 5'd16; end
                // Pausa (valid = 0)
                7: begin tx_in_valid <= 1'b0; tx_next_count <= 5'd15; end
                // Nova escrita após retorno
                8: begin tx_in_valid <= 1'b1; tx_next_count <= 5'd16; end
                default: begin
                    tx_valid <= 1'b0;
                    done     <= 1'b1;
                end
            endcase
            step <= step + 1;
        end else if (done) begin
            tx_valid <= 1'b0;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: converte transações do Generator em sinais de entrada do duv
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic [ADDR_W:0]   tx_next_count,
    input  logic              tx_in_valid,
    output logic              drv_ready,
    output logic              in_valid,
    output logic [ADDR_W:0]   next_count
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_valid   <= 1'b0;
            next_count <= '0;
        end else if (tx_valid) begin
            in_valid   <= tx_in_valid;
            next_count <= tx_next_count;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os pinos do duv e repassa ao Checker
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_valid,
    input  logic [ADDR_W:0]   next_count,
    input  logic              in_ready,
    input  logic              inc,
    input  logic              wr_en,
    output logic              mon_valid,
    output logic              mon_in_valid,
    output logic [ADDR_W:0]   mon_next_count,
    output logic              mon_in_ready,
    output logic              mon_inc,
    output logic              mon_wr_en
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mon_valid      <= 1'b0;
            mon_in_valid   <= 1'b0;
            mon_next_count <= '0;
            mon_in_ready   <= 1'b0;
            mon_inc        <= 1'b0;
            mon_wr_en      <= 1'b0;
        end else begin
            mon_valid      <= 1'b1;
            mon_in_valid   <= in_valid;
            mon_next_count <= next_count;
            mon_in_ready   <= in_ready;
            mon_inc        <= inc;
            mon_wr_en      <= wr_en;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER (Scoreboard): obtém sinais do padrão ouro via VPI e compara com duv
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int ADDR_W = 4
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              mon_valid,
    input  logic              mon_in_valid,
    input  logic [ADDR_W:0]   mon_next_count,
    input  logic              mon_in_ready,
    input  logic              mon_inc,
    input  logic              mon_wr_en,
    output int                pass_count,
    output int                fail_count
);
    int exp_in_ready;
    int exp_inc;
    int exp_wr_en;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pass_count = 0;
            fail_count = 0;
            $golden_entrada(0, 0, 0, exp_in_ready, exp_inc, exp_wr_en);
        end else if (mon_valid) begin
            $golden_entrada(1, mon_in_valid, mon_next_count, exp_in_ready, exp_inc, exp_wr_en);
            if (mon_in_ready === exp_in_ready[0] &&
                mon_inc      === exp_inc[0] &&
                mon_wr_en    === exp_wr_en[0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] t=%0t in_valid=%0b next_count=%0d | duv(ready=%0b inc=%0b wr_en=%0b) EXP(ready=%0b inc=%0b wr_en=%0b)",
                         $time, mon_in_valid, mon_next_count,
                         mon_in_ready, mon_inc, mon_wr_en,
                         exp_in_ready[0], exp_inc[0], exp_wr_en[0]);
            end
        end
    end
endmodule

// -----------------------------------------------------------------------------
// TOP DO TESTBENCH
// -----------------------------------------------------------------------------
module tb_fsm_entrada_moore;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_ready;
    logic              tx_valid;
    logic [ADDR_W:0]   tx_next_count;
    logic              tx_in_valid;
    logic              gen_done;

    logic              in_valid;
    logic [ADDR_W:0]   next_count;
    logic              in_ready;
    logic              inc;
    logic              wr_en;

    logic              mon_valid;
    logic              mon_in_valid;
    logic [ADDR_W:0]   mon_next_count;
    logic              mon_in_ready;
    logic              mon_inc;
    logic              mon_wr_en;
    int                pass_count;
    int                fail_count;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.ADDR_W(ADDR_W)) u_generator (.done(gen_done), .*);
    tb_driver #(.ADDR_W(ADDR_W)) u_driver (.*);

    // Adaptação sinais planos <-> structs do DUV
    valid_ready_m2s_t duv_vr_m2s;
    valid_ready_s2m_t duv_vr_s2m;
    assign duv_vr_m2s.valid = in_valid;
    assign duv_vr_m2s.data  = 16'h0000;
    assign in_ready         = duv_vr_s2m.ready;

    fsm_entrada_moore #(.ADDR_W(ADDR_W)) duv (
        .clk        (clk),
        .rst_n      (rst_n),
        .valid_ready_in_m2s (duv_vr_m2s),
        .next_count (next_count),
        .valid_ready_in_s2m (duv_vr_s2m),
        .inc        (inc),
        .wr_en      (wr_en)
    );

    tb_monitor #(.ADDR_W(ADDR_W)) u_monitor (.*);
    tb_checker #(.ADDR_W(ADDR_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_fsm_entrada_moore.vcd");
        $dumpvars(0, tb_fsm_entrada_moore);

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
