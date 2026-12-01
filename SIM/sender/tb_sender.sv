`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: gera transações de escrita/leitura para o Driver
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    output logic              tx_valid,
    output logic              tx_in_valid,
    output logic [DATA_W-1:0] tx_in_data,
    output logic              tx_out_ack,
    output logic              done
);
    int step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step        <= 0;
            tx_valid    <= 1'b0;
            tx_in_valid <= 1'b0;
            tx_in_data  <= '0;
            tx_out_ack  <= 1'b0;
            done        <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            case (step)
                // Idle
                0: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b0; end
                // Escreve 3 palavras sem ACK na saída
                1: begin tx_in_valid <= 1'b1; tx_in_data <= 16'h1111; tx_out_ack <= 1'b0; end
                2: begin tx_in_valid <= 1'b1; tx_in_data <= 16'h2222; tx_out_ack <= 1'b0; end
                3: begin tx_in_valid <= 1'b1; tx_in_data <= 16'h3333; tx_out_ack <= 1'b0; end
                // Para escrita e consome com ACK
                4: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b1; end
                5: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b1; end
                6: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b1; end
                // Escrita e leitura simultâneas
                7: begin tx_in_valid <= 1'b1; tx_in_data <= 16'h4444; tx_out_ack <= 1'b1; end
                8: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b1; end
                // Aguarda 2 ciclos para esvaziar o sincronizador de out_ack
                9: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b0; end
                10: begin tx_in_valid <= 1'b0; tx_in_data <= 16'h0000; tx_out_ack <= 1'b0; end
                default: begin
                    if (step >= 11 && step <= 26) begin
                        // Enche a fila com 16 palavras (0xA000..0xA00F)
                        tx_in_valid <= 1'b1;
                        tx_in_data  <= 16'hA000 + (step - 11);
                        tx_out_ack  <= 1'b0;
                    end else if (step == 27 || step == 28) begin
                        // Tentativa de escrita com fila cheia (in_ready deve ser 0)
                        tx_in_valid <= 1'b1;
                        tx_in_data  <= 16'hDEAD;
                        tx_out_ack  <= 1'b0;
                    end else if (step >= 29 && step <= 47) begin
                        // Drena as 16 palavras da fila (+2 ciclos do sincronizador)
                        tx_in_valid <= 1'b0;
                        tx_in_data  <= 16'h0000;
                        tx_out_ack  <= 1'b1;
                    end else begin
                        tx_valid <= 1'b0;
                        done     <= 1'b1;
                    end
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
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic              tx_in_valid,
    input  logic [DATA_W-1:0] tx_in_data,
    input  logic              tx_out_ack,
    output logic              drv_ready,
    output logic              in_valid,
    output logic [DATA_W-1:0] in_data,
    output logic              out_ack
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_valid <= 1'b0;
            in_data  <= '0;
            out_ack  <= 1'b0;
        end else if (tx_valid) begin
            in_valid <= tx_in_valid;
            in_data  <= tx_in_data;
            out_ack  <= tx_out_ack;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente os pinos do duv e repassa ao Checker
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
    input  logic [DATA_W-1:0] out_data,
    output logic              mon_valid,
    output logic              mon_in_valid,
    output logic [DATA_W-1:0] mon_in_data,
    output logic              mon_out_ack,
    output logic              mon_in_ready,
    output logic              mon_out_req,
    output logic [DATA_W-1:0] mon_out_data
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mon_valid    <= 1'b0;
            mon_in_valid <= 1'b0;
            mon_in_data  <= '0;
            mon_out_ack  <= 1'b0;
            mon_in_ready <= 1'b0;
            mon_out_req  <= 1'b0;
            mon_out_data <= '0;
        end else begin
            mon_valid    <= 1'b1;
            mon_in_valid <= in_valid;
            mon_in_data  <= in_data;
            mon_out_ack  <= out_ack;
            mon_in_ready <= in_ready;
            mon_out_req  <= out_req;
            mon_out_data <= out_data;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER (Scoreboard): obtém sinais do padrão ouro via VPI e compara com duv
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              mon_valid,
    input  logic              mon_in_valid,
    input  logic [DATA_W-1:0] mon_in_data,
    input  logic              mon_out_ack,
    input  logic              mon_in_ready,
    input  logic              mon_out_req,
    input  logic [DATA_W-1:0] mon_out_data,
    output int                pass_count,
    output int                fail_count
);
    int exp_in_ready;
    int exp_out_req;
    int exp_out_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pass_count = 0;
            fail_count = 0;
            $golden_sender(0, 0, 0, 0, exp_in_ready, exp_out_req, exp_out_data);
        end else if (mon_valid) begin
            $golden_sender(1, mon_in_valid, mon_in_data, mon_out_ack,
                           exp_in_ready, exp_out_req, exp_out_data);
            if (mon_in_ready === exp_in_ready[0] &&
                mon_out_req  === exp_out_req[0] &&
                mon_out_data === exp_out_data[DATA_W-1:0]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] t=%0t in_v=%0b in_d=%h ack=%0b | duv(rdy=%0b req=%0b d=%h) EXP(rdy=%0b req=%0b d=%h)",
                         $time, mon_in_valid, mon_in_data, mon_out_ack,
                         mon_in_ready, mon_out_req, mon_out_data,
                         exp_in_ready[0], exp_out_req[0], exp_out_data[DATA_W-1:0]);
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

    logic              drv_ready;
    logic              tx_valid;
    logic              tx_in_valid;
    logic [DATA_W-1:0] tx_in_data;
    logic              tx_out_ack;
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
