`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// 1. GENERATOR: envia 16 palavras via REQ/ACK e depois consome na saída
// -----------------------------------------------------------------------------
module tb_generator #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              drv_ready,
    input  logic              in_ack,
    input  logic              rx_done,
    input  logic              out_done,
    output logic              tx_in_req,
    output logic [DATA_W-1:0] tx_in_data,
    output logic              tx_out_ready,
    output logic              done
);
    typedef enum logic [2:0] {
        GEN_REQ_HIGH = 3'd0,
        GEN_WAIT_ACK = 3'd1,
        GEN_REQ_LOW  = 3'd2,
        GEN_WAIT_RX  = 3'd3,
        GEN_CONSUME  = 3'd4,
        GEN_FINISH   = 3'd5
    } gen_state_t;

    gen_state_t state;
    int word_idx;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= GEN_REQ_HIGH;
            word_idx     <= 0;
            tx_in_req    <= 1'b0;
            tx_in_data   <= '0;
            tx_out_ready <= 1'b0;
            done         <= 1'b0;
        end else if (drv_ready && !done) begin
            case (state)
                GEN_REQ_HIGH: begin
                    tx_in_req  <= 1'b1;
                    tx_in_data <= 16'hB000 + word_idx[15:0];
                    state      <= GEN_WAIT_ACK;
                end
                GEN_WAIT_ACK: begin
                    if (in_ack) begin
                        tx_in_req <= 1'b0;
                        state     <= GEN_REQ_LOW;
                    end
                end
                GEN_REQ_LOW: begin
                    if (!in_ack) begin
                        if (word_idx == 15) begin
                            state <= GEN_WAIT_RX;
                        end else begin
                            word_idx <= word_idx + 1;
                            state    <= GEN_REQ_HIGH;
                        end
                    end
                end
                GEN_WAIT_RX: begin
                    if (rx_done) begin
                        tx_out_ready <= 1'b1;
                        state        <= GEN_CONSUME;
                    end
                end
                GEN_CONSUME: begin
                    if (out_done) begin
                        tx_out_ready <= 1'b0;
                        state        <= GEN_FINISH;
                    end
                end
                GEN_FINISH: begin
                    done <= 1'b1;
                end
            endcase
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              tx_in_req,
    input  logic [DATA_W-1:0] tx_in_data,
    input  logic              tx_out_ready,
    output logic              drv_ready,
    output req_ack_m2s_t      req_ack_in_m2s,
    output rx_out_s2m_t       rx_out_s2m
);
    assign drv_ready = rst_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            req_ack_in_m2s  <= '0;
            rx_out_s2m <= '0;
        end else begin
            req_ack_in_m2s.req        <= tx_in_req;
            req_ack_in_m2s.data       <= tx_in_data;
            rx_out_s2m.out_ready <= tx_out_ready;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  req_ack_m2s_t      req_ack_in_m2s,
    input  req_ack_s2m_t      req_ack_in_s2m,
    input  rx_out_m2s_t       rx_out_m2s,
    input  rx_out_s2m_t       rx_out_s2m,
    output logic              mon_valid,
    output logic              mon_rst_n,
    output logic              mon_in_ack,
    output logic [DATA_W-1:0] mon_in_data,
    output logic              mon_out_valid,
    output logic              mon_out_ready,
    output logic [DATA_W-1:0] mon_data_out
);
    always_ff @(posedge clk) begin
        mon_valid     <= 1'b1;
        mon_rst_n     <= rst_n;
        mon_in_ack    <= req_ack_in_s2m.ack;
        mon_in_data   <= req_ack_in_m2s.data;
        mon_out_valid <= rx_out_m2s.out_valid;
        mon_out_ready <= rx_out_s2m.out_ready;
        mon_data_out  <= rx_out_m2s.data_out;
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic              clk,
    input  logic              mon_valid,
    input  logic              mon_rst_n,
    input  logic              mon_in_ack,
    input  logic [DATA_W-1:0] mon_in_data,
    input  logic              mon_out_valid,
    input  logic              mon_out_ready,
    input  logic [DATA_W-1:0] mon_data_out
);
    int pass_count = 0;
    int fail_count = 0;
    logic prev_ack = 1'b0;

    int exp_data;
    int exp_ok;

    always @(posedge clk) begin
        if (mon_valid) begin
            logic in_fire;
            logic out_fire;
            in_fire  = mon_rst_n && mon_in_ack && !prev_ack;
            out_fire = mon_rst_n && mon_out_valid && mon_out_ready;
            prev_ack <= mon_rst_n ? mon_in_ack : 1'b0;

            $golden_receiver(mon_rst_n, in_fire, mon_in_data, out_fire, exp_data, exp_ok);

            if (!exp_ok) begin
                fail_count++;
                $display("[FAIL] t=%0t | Erro na fila do modelo ouro", $time);
            end else if (out_fire) begin
                if (mon_data_out === exp_data[DATA_W-1:0]) begin
                    pass_count++;
                end else begin
                    fail_count++;
                    $display("[DATA FAIL] t=%0t | duv=%h EXP=%h", $time, mon_data_out, exp_data[DATA_W-1:0]);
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

    logic              drv_ready;
    logic              tx_in_req;
    logic [DATA_W-1:0] tx_in_data;
    logic              tx_out_ready;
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
        .clk          (clk),
        .rst_n        (rst_n),
        .drv_ready    (drv_ready),
        .in_ack       (req_ack_in_s2m.ack),
        .rx_done      (rx_out_m2s.rx_done),
        .out_done     (rx_out_m2s.out_done),
        .tx_in_req    (tx_in_req),
        .tx_in_data   (tx_in_data),
        .tx_out_ready (tx_out_ready),
        .done         (gen_done)
    );

    tb_driver #(.DATA_W(DATA_W)) u_driver (.*);

    receiver #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) duv (.*);

    tb_monitor #(.DATA_W(DATA_W)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    initial begin
        $dumpfile("SIM/tb_receiver.vcd");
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
