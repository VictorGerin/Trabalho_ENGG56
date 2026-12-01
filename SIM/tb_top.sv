`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: envia 16 palavras e depois consome na saída do receiver
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    input  logic              rx_done,
    input  logic              out_done,
    output logic              tx_valid,
    output logic              tx_in_valid,
    output logic [DATA_W-1:0] tx_in_data,
    output logic              tx_out_ready,
    output logic              done
);
    int step;
    typedef enum logic [1:0] {
        GEN_SEND       = 2'd0,
        GEN_WAIT_RX    = 2'd1,
        GEN_CONSUME    = 2'd2,
        GEN_FINISH     = 2'd3
    } gen_state_t;

    gen_state_t state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= GEN_SEND;
            step         <= 0;
            tx_valid     <= 1'b0;
            tx_in_valid  <= 1'b0;
            tx_in_data   <= '0;
            tx_out_ready <= 1'b0;
            done         <= 1'b0;
        end else if (drv_ready && !done) begin
            tx_valid <= 1'b1;
            case (state)
                GEN_SEND: begin
                    if (step < 16) begin
                        tx_in_valid  <= 1'b1;
                        tx_in_data   <= 16'hA000 + step[15:0];
                        tx_out_ready <= 1'b0;
                        step         <= step + 1;
                    end else begin
                        tx_in_valid  <= 1'b0;
                        tx_in_data   <= 16'h0000;
                        tx_out_ready <= 1'b0;
                        state        <= GEN_WAIT_RX;
                    end
                end
                GEN_WAIT_RX: begin
                    tx_in_valid  <= 1'b0;
                    tx_out_ready <= 1'b0;
                    if (rx_done) begin
                        state <= GEN_CONSUME;
                    end
                end
                GEN_CONSUME: begin
                    tx_in_valid  <= 1'b0;
                    tx_out_ready <= 1'b1;
                    if (out_done) begin
                        tx_out_ready <= 1'b0;
                        state        <= GEN_FINISH;
                    end
                end
                GEN_FINISH: begin
                    tx_valid <= 1'b0;
                    done     <= 1'b1;
                end
            endcase
        end else if (done) begin
            tx_valid <= 1'b0;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: converte transações do Generator em sinais de entrada do DUT
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_valid,
    input  logic              tx_in_valid,
    input  logic [DATA_W-1:0] tx_in_data,
    input  logic              tx_out_ready,
    output logic              drv_ready,
    output logic              in_valid,
    output logic [DATA_W-1:0] in_data,
    output logic              out_ready
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_valid  <= 1'b0;
            in_data   <= '0;
            out_ready <= 1'b0;
        end else if (tx_valid) begin
            in_valid  <= tx_in_valid;
            in_data   <= tx_in_data;
            out_ready <= tx_out_ready;
        end else begin
            in_valid  <= 1'b0;
            out_ready <= 1'b0;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa passivamente entradas e saídas do sistema (sender+receiver)
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_valid,
    input  logic [DATA_W-1:0] in_data,
    input  logic              out_ready,
    input  logic              in_ready,
    input  logic              rx_done,
    input  logic [DATA_W-1:0] data_out,
    input  logic              out_valid,
    input  logic              out_done,
    output logic              mon_valid,
    output logic              mon_rst_n,
    output logic              mon_in_valid,
    output logic [DATA_W-1:0] mon_in_data,
    output logic              mon_out_ready,
    output logic              mon_in_ready,
    output logic              mon_rx_done,
    output logic [DATA_W-1:0] mon_data_out,
    output logic              mon_out_valid,
    output logic              mon_out_done
);
    always_ff @(posedge clk) begin
        mon_valid     <= 1'b1;
        mon_rst_n     <= rst_n;
        mon_in_valid  <= in_valid;
        mon_in_data   <= in_data;
        mon_out_ready <= out_ready;
        mon_in_ready  <= in_ready;
        mon_rx_done   <= rx_done;
        mon_data_out  <= data_out;
        mon_out_valid <= out_valid;
        mon_out_done  <= out_done;
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER: compara saídas do DUT contra $golden_top e valida dados recebidos
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              mon_valid,
    input  logic              mon_rst_n,
    input  logic              mon_in_valid,
    input  logic [DATA_W-1:0] mon_in_data,
    input  logic              mon_out_ready,
    input  logic              mon_in_ready,
    input  logic              mon_rx_done,
    input  logic [DATA_W-1:0] mon_data_out,
    input  logic              mon_out_valid,
    input  logic              mon_out_done
);
    int pass_count = 0;
    int fail_count = 0;
    int rx_word_idx = 0;

    int exp_data;
    int exp_ok;

    always @(posedge clk) begin
        if (mon_valid) begin
            logic in_fire;
            logic out_fire;
            in_fire  = mon_rst_n && mon_in_valid && mon_in_ready;
            out_fire = mon_rst_n && mon_out_valid && mon_out_ready;

            $golden_top(
                mon_rst_n,
                in_fire,
                mon_in_data,
                out_fire,
                exp_data,
                exp_ok
            );

            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Erro na fila do modelo ouro (overflow/underflow)", $time);
            end else if (out_fire) begin
                rx_word_idx++;
                if (mon_data_out === exp_data[DATA_W-1:0]) begin
                    pass_count++;
                end else begin
                    fail_count++;
                    $display("[DATA FAIL] idx=%0d t=%0t | DUT=%h EXP=%h", rx_word_idx - 1, $time, mon_data_out, exp_data[DATA_W-1:0]);
                end
            end
        end
    end

    task automatic report();
        $display("Resumo TOP: PASS=%0d, FAIL=%0d, Palavras recebidas=%0d", pass_count, fail_count, rx_word_idx);
        if (fail_count == 0 && rx_word_idx == 16)
            $display("TESTBENCH PASSED");
        else
            $display("TESTBENCH FAILED");
    endtask
endmodule

// -----------------------------------------------------------------------------
// 5. TOP: conecta Generator -> Driver -> (Sender + Receiver) -> Monitor -> Checker
// -----------------------------------------------------------------------------
module tb_top;
    localparam int DATA_W = 16;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic clk;
    logic rst_n;

    logic              drv_ready;
    logic              tx_valid;
    logic              tx_in_valid;
    logic [DATA_W-1:0] tx_in_data;
    logic              tx_out_ready;
    logic              gen_done;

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

    logic              mon_valid;
    logic              mon_rst_n;
    logic              mon_in_valid;
    logic [DATA_W-1:0] mon_in_data;
    logic              mon_out_ready;
    logic              mon_in_ready;
    logic              mon_rx_done;
    logic [DATA_W-1:0] mon_data_out;
    logic              mon_out_valid;
    logic              mon_out_done;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator #(.DATA_W(DATA_W)) u_generator (.* , .done(gen_done));
    tb_driver    #(.DATA_W(DATA_W)) u_driver    (.*);

    sender #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_sender (
        .clk      (clk),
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
        .clk       (clk),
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

    tb_monitor #(.DATA_W(DATA_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_top.vcd");
        $dumpvars(0, tb_top);

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        fork
            begin
                wait (gen_done);
                repeat (4) @(posedge clk);
            end
            begin
                repeat (400) @(posedge clk);
                $display("[TIMEOUT] t=%0t | rx_done=%b out_done=%b link_req=%b link_ack=%b",
                         $time, rx_done, out_done, link_req, link_ack);
            end
        join_any
        disable fork;

        u_checker.report();
        $finish;
    end
endmodule
