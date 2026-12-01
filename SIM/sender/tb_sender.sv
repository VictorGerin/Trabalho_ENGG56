`timescale 1ns / 1ps

// =============================================================================
// Testbench do Sender em nível de TRANSAÇÃO
//
//   GENERATOR --(fila VPI 0: descritores)--> DRIVER --(pinos)--> DUV
//   DUV --(pinos)--> MONITOR --(filas VPI 1 e 2: palavras)--> CHECKER <-> $golden_sender
//   DRIVER --(fila VPI 3: fim de transação)--> CHECKER
//
// Uma transação = um bloco completo de 16 palavras, começando com reset.
// O descritor guarda tudo o que o Driver precisa para gerar a transação.
// =============================================================================

// Campos do descritor (ordem do $q_push na fila 0)
//  0 id            identificador do caso de teste (-1 = fim)
//  1 n_words       palavras que o Driver tenta enviar (>16 testa o bloqueio)
//  2 data_mode     0 INC, 1 RAND, 2 ZERO, 3 ONES, 4 AA55, 5 WALK1, 6 WALK0
//  3 seed          semente / valor base
//  4 in_gap_min    ciclos sem VALID entre palavras (mín.)
//  5 in_gap_max    (máx.)
//  6 ack_rise_min  atraso do ACK após ver REQ=1 (ciclos)
//  7 ack_rise_max
//  8 ack_fall_min  atraso do ACK cair após ver REQ=0 (ciclos)
//  9 ack_fall_max
// 10 ack_hold      não responde ACK até N palavras terem entrado (16 = memória cheia)
// 11 rst_point     0 NONE, 1 IN_K, 2 REQ_HI, 3 ACK_HI, 4 ACK_LO, 5 DONE
// 12 rst_arg       k (palavras aceitas ou handshakes concluídos)
// 13 rst_len       ciclos de reset no início (0 = pulso curto de 1 ns)
// 14 spurious_ack  ciclos de ACK falso (sem REQ) no início da transação
// 15 valid_at_rst  1 = IN_VALID já alto durante o reset
// 16 noise         1 = DATA_IN muda aleatoriamente quando não há VALID

localparam int RST_NONE   = 0;
localparam int RST_IN_K   = 1;
localparam int RST_REQ_HI = 2;
localparam int RST_ACK_HI = 3;
localparam int RST_ACK_LO = 4;
localparam int RST_DONE   = 5;

// Descritor de transação (mesma ordem dos campos na fila VPI 0)
typedef struct packed {
    int id;
    int n_words;
    int data_mode;
    int seed;
    int gmin;
    int gmax;
    int rmin;
    int rmax;
    int fmin;
    int fmax;
    int hold;
    int rst_point;
    int rst_arg;
    int rst_len;
    int spurious;
    int valid_at_rst;
    int noise;
} txn_t;

// -----------------------------------------------------------------------------
// 1. GENERATOR: descreve os casos de teste e enfileira os descritores (fila 0)
// -----------------------------------------------------------------------------
module tb_generator;
    int n;   // número de transações geradas; também é o id da próxima

    // Task estática: chamada em sequência por um único initial, sem reentrância
    task txn(
        input string name,
        input int n_words, input int data_mode, input int seed,
        input int gmin, input int gmax,
        input int rmin, input int rmax, input int fmin, input int fmax,
        input int hold = 0,
        input int rst_point = RST_NONE, input int rst_arg = 0, input int rst_len = 3,
        input int spurious = 0, input int valid_at_rst = 0, input int noise = 0
    );
        n++;   // id sequencial: 1, 2, 3...
        $q_push(0, n, n_words, data_mode, seed, gmin, gmax, rmin, rmax, fmin, fmax,
                hold, rst_point, rst_arg, rst_len, spurious, valid_at_rst, noise);
        $display("  [%2d] %s", n, name);
    endtask

    initial begin
        n = 0;
        $q_clear(0);
        $display("Casos de teste (transações de 16 palavras):");
        //                                                     n  mode seed      gap      rise      fall
        txn("Nominal (sem intervalos)",                    16, 0, 16'h1000,  0, 0,    0, 0,     0, 0);
        txn("Entrada rápida, ACK lento",                   16, 0, 16'h2000,  0, 0,   10, 20,   10, 20);
        txn("Entrada lenta, ACK rápido",                   16, 0, 16'h3000,  8, 15,   0, 0,     0, 0);
        txn("Memória cheia (ACK só após 16 palavras)",     16, 0, 16'h4000,  0, 0,    0, 1,     0, 1, 16);
        txn("Aleatório seed A",                            16, 1, 32'h1234,  0, 6,    0, 12,    0, 12, 0, RST_NONE, 0, 3, 0, 0, 1);
        txn("Aleatório seed B",                            16, 1, 32'hBEEF,  0, 6,    0, 12,    0, 12, 0, RST_NONE, 0, 3, 0, 0, 1);
        txn("Aleatório seed C",                            16, 1, 32'h0F0F,  0, 3,    0, 30,    0, 30, 0, RST_NONE, 0, 3, 0, 0, 1);
        txn("Aleatório seed D",                            16, 1, 32'h7777,  0, 20,   0, 3,     0, 3,  0, RST_NONE, 0, 3, 0, 0, 1);
        txn("ACK com atraso mínimo",                       16, 0, 16'h9000,  0, 0,    0, 0,     0, 0);
        txn("ACK muito lento (150-300 ciclos)",           16, 0, 16'hA000,  0, 2,  150, 300, 150, 300);
        txn("17 palavras (17ª deve ser bloqueada)",       17, 0, 16'hB000,  0, 0,    2, 4,     2, 4);
        txn("20 palavras com memória cheia",              20, 0, 16'hC000,  0, 0,    0, 0,     0, 0, 16);
        txn("20 palavras com ACK rápido",                 20, 0, 16'hD000,  0, 1,    0, 0,     0, 0);
        txn("IN_VALID alto durante o reset",              16, 0, 16'hE000,  0, 0,    1, 2,     1, 2, 0, RST_NONE, 0, 5, 0, 1);
        txn("Padrão 0x0000",                              16, 2, 0,         0, 2,    0, 3,     0, 3);
        txn("Padrão 0xFFFF",                              16, 3, 0,         0, 2,    0, 3,     0, 3);
        txn("Padrão 0xAAAA/0x5555",                       16, 4, 0,         0, 2,    0, 3,     0, 3);
        txn("Padrão walking-1",                           16, 5, 0,         0, 2,    0, 3,     0, 3);
        txn("Padrão walking-0",                           16, 6, 0,         0, 2,    0, 3,     0, 3);
        txn("DATA_IN com ruído fora do handshake",        16, 0, 16'h5000,  2, 5,    0, 5,     0, 5, 0, RST_NONE, 0, 3, 0, 0, 1);
        txn("Reset durante a captura (5 palavras)",       16, 0, 16'h6000,  0, 0,    0, 0,     0, 0, 16, RST_IN_K, 5);
        txn("Reset durante a captura (9 palavras)",       16, 0, 16'h6100,  1, 3,    2, 4,     2, 4, 0, RST_IN_K, 9);
        txn("Reset com REQ alto (antes do ACK)",          16, 0, 16'h7000,  0, 0,   10, 10,    1, 1, 0, RST_REQ_HI, 3);
        txn("Reset com ACK alto",                         16, 0, 16'h7100,  0, 0,    2, 2,     6, 6, 0, RST_ACK_HI, 7);
        txn("Reset esperando ACK cair",                   16, 0, 16'h7200,  0, 0,    1, 1,    10, 10, 0, RST_ACK_LO, 10);
        txn("Reset após o fim do bloco",                  16, 0, 16'h8000,  0, 0,    0, 2,     0, 2, 0, RST_DONE);
        txn("Nova transação completa após resets",        16, 1, 32'h4242,  0, 4,    0, 4,     0, 4);
        txn("Reset curto (pulso de 1 ns)",                16, 0, 16'h8100,  0, 0,    0, 2,     0, 2, 0, RST_NONE, 0, 0);
        txn("Reset longo (50 ciclos)",                    16, 0, 16'h8200,  0, 0,    0, 2,     0, 2, 0, RST_NONE, 0, 50);
        txn("Pulso de reset curto no meio da captura",    16, 0, 16'h8300,  1, 2,    0, 2,     0, 2, 0, RST_IN_K, 6, 0);
        txn("Consecutiva 1",                              16, 0, 16'h9100,  0, 1,    0, 1,     0, 1);
        txn("Consecutiva 2",                              16, 0, 16'h9200,  0, 1,    0, 1,     0, 1);
        txn("Consecutiva 3",                              16, 0, 16'h9300,  0, 1,    0, 1,     0, 1);
        txn("ACK falso sem REQ no início",                16, 0, 16'hF000,  0, 0,    0, 2,     0, 2, 0, RST_NONE, 0, 3, 6);
        txn("ACK demora a cair (40-60 ciclos)",           16, 0, 16'hF100,  0, 0,    0, 1,    40, 60);

        $q_push(0, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0); // fim
        $display("Total: %0d transações\n", n);
    end
endmodule

// -----------------------------------------------------------------------------
// 2. DRIVER: transforma cada descritor em uma transação nos pinos do DUV
// -----------------------------------------------------------------------------
module tb_driver #(
    parameter int DATA_W = 16,
    parameter int BLOCK  = 16
)(
    input  logic              clk,
    input  logic              in_ready,
    input  logic              out_req,
    output logic              rst_n,
    output logic              in_valid,
    output logic [DATA_W-1:0] in_data,
    output logic              out_ack,
    output int                drv_fail,
    output int                n_txn,
    output logic              done
);
    // Descritor atual
    txn_t t;
    int   f [0:16];   // campos lidos da fila (o VPI não escreve direto em campos de struct)

    // Estado da transação
    int   in_acc;      // palavras aceitas (visto pelo Driver)
    int   hs;          // handshakes REQ/ACK concluídos
    logic in_done, ack_done, aborted;
    int unsigned rs;   // estado do gerador pseudoaleatório (xorshift32)

    function automatic int unsigned rnd();
        rs = rs ^ (rs << 13);
        rs = rs ^ (rs >> 17);
        rs = rs ^ (rs << 5);
        return rs;
    endfunction

    function automatic int rr(input int lo, input int hi);
        if (hi <= lo) return lo;
        return lo + int'(rnd() % (hi - lo + 1));
    endfunction

    function automatic logic [DATA_W-1:0] pat(input int i);
        case (t.data_mode)
            0: pat = t.seed[DATA_W-1:0] + i[DATA_W-1:0];
            1: pat = rnd();
            2: pat = '0;
            3: pat = '1;
            4: pat = (i % 2) ? 16'h5555 : 16'hAAAA;
            5: pat = 16'h0001 << (i % DATA_W);
            6: pat = ~(16'h0001 << (i % DATA_W));
            default: pat = '0;
        endcase
    endfunction

    // ---- Thread de entrada: protocolo VALID / READY ----
    task thread_in;
        int i, k, g, lim, waited;
        logic acc;
        if (t.spurious > 0) repeat (t.spurious + 6) @(negedge clk);
        for (i = 0; i < t.n_words; i++) begin
            g = (i == 0 && t.valid_at_rst) ? 0 : rr(t.gmin, t.gmax);
            for (k = 0; k < g; k++) begin
                @(negedge clk);
                in_valid = 1'b0;
                if (t.noise) in_data = rnd();
            end
            // Com IN_VALID alto no reset, a palavra 0 já está nos pinos desde o reset
            if (!(i == 0 && t.valid_at_rst)) @(negedge clk);
            in_valid = 1'b1;
            in_data  = pat(i);
            // VALID fica alto até o handshake (palavras >= 16 devem ficar bloqueadas)
            lim    = (i < BLOCK) ? 20000 : 30;
            waited = 0;
            acc    = in_ready;           // READY estável da descida até a próxima subida
            @(posedge clk);
            waited++;
            while (!acc && waited < lim) begin
                @(negedge clk);
                acc = in_ready;
                @(posedge clk);
                waited++;
            end
            if (acc) begin
                in_acc++;
            end else if (i < BLOCK) begin
                drv_fail++;
                $display("[FAIL] txn %0d: palavra %0d não foi aceita (timeout) t=%0t", t.id, i, $time);
            end
        end
        @(negedge clk);
        in_valid = 1'b0;
        in_done  = 1'b1;
    endtask

    // ---- Thread do lado REQ/ACK: emula o Receiver ----
    task thread_ack;
        int d;
        if (t.spurious > 0) begin
            @(negedge clk);
            out_ack = 1'b1;              // ACK falso, sem REQ
            repeat (t.spurious) @(negedge clk);
            out_ack = 1'b0;
        end
        while (hs < BLOCK) begin
            @(negedge clk);
            while (!out_req) @(negedge clk);
            while (in_acc < t.hold && in_acc < BLOCK) @(negedge clk);
            d = rr(t.rmin, t.rmax);
            repeat (d) @(negedge clk);
            out_ack = 1'b1;
            while (out_req) @(negedge clk);
            d = rr(t.fmin, t.fmax);
            repeat (d) @(negedge clk);
            out_ack = 1'b0;
            hs++;
        end
        ack_done = 1'b1;
    endtask

    // ---- Thread de reset no meio da transação ----
    task thread_rst;
        logic trig;
        trig = 1'b0;
        if (t.rst_point != RST_NONE && t.rst_point != RST_DONE) begin
            while (!trig && !(in_done && ack_done)) begin
                @(negedge clk);
                case (t.rst_point)
                    RST_IN_K:   trig = (in_acc >= t.rst_arg);
                    RST_REQ_HI: trig = (hs == t.rst_arg) && out_req && !out_ack;
                    RST_ACK_HI: trig = (hs == t.rst_arg) && out_req && out_ack;
                    RST_ACK_LO: trig = (hs == t.rst_arg) && !out_req && out_ack;
                    default:    trig = 1'b0;
                endcase
            end
            if (trig) begin
                aborted = 1'b1;
                disable thread_in;
                disable thread_ack;
                #1 rst_n = 1'b0;             // assertion assíncrona (meio do ciclo)
                if (t.rst_len == 0) #1 rst_n = 1'b1;
                $display("  txn %2d: reset aplicado (ponto %0d, k=%0d) t=%0t", t.id, t.rst_point, t.rst_arg, $time);
            end else begin
                drv_fail++;
                $display("[FAIL] txn %0d: ponto de reset %0d (k=%0d) nunca ocorreu", t.id, t.rst_point, t.rst_arg);
            end
        end
    endtask

    // ---- Reset no início de cada transação ----
    task apply_reset;
        @(negedge clk);
        out_ack  = 1'b0;
        in_valid = t.valid_at_rst ? 1'b1 : 1'b0;
        in_data  = t.valid_at_rst ? pat(0) : '0;
        #1 rst_n = 1'b0;
        if (t.rst_len == 0) begin
            #1 rst_n = 1'b1;                 // pulso curto: só a parte assíncrona atua
            @(negedge clk);
        end else begin
            repeat (t.rst_len) @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    initial begin
        rst_n    = 1'b0;
        in_valid = 1'b0;
        in_data  = '0;
        out_ack  = 1'b0;
        drv_fail = 0;
        n_txn    = 0;
        done     = 1'b0;
        repeat (2) @(negedge clk);

        t.id = 0;
        while (t.id >= 0) begin
            while ($q_empty(0)) @(negedge clk);
            $q_pop(0, f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8],
                   f[9], f[10], f[11], f[12], f[13], f[14], f[15], f[16]);
            t = {f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8],
                 f[9], f[10], f[11], f[12], f[13], f[14], f[15], f[16]};
            if (t.id >= 0) begin
                rs       = (t.seed == 0) ? 32'h2545F491 : t.seed;
                in_acc   = 0;
                hs       = 0;
                in_done  = 1'b0;
                ack_done = 1'b0;
                aborted  = 1'b0;
                n_txn++;

                apply_reset();
                fork
                    thread_in();
                    thread_ack();
                    thread_rst();
                join

                if (!aborted) repeat (40) @(negedge clk);  // janela para detectar um 17º REQ
                // Fim da transação para o Checker: (id, abortada, entradas esperadas, saídas esperadas)
                $q_push(3, t.id, aborted, (t.n_words < BLOCK) ? t.n_words : BLOCK, BLOCK);
                repeat (2) @(negedge clk);
                if (!aborted && t.rst_point == RST_DONE) begin
                    // Reset após o bloco completo: READY deve voltar a 1 depois dele
                    #1 rst_n = 1'b0;
                    repeat (3) @(negedge clk);
                    rst_n = 1'b1;
                    repeat (3) @(negedge clk);
                    if (in_ready !== 1'b1) begin
                        drv_fail++;
                        $display("[FAIL] txn %0d: IN_READY não voltou a 1 após o reset", t.id);
                    end
                end
            end
        end
        done = 1'b1;
    end
endmodule

// -----------------------------------------------------------------------------
// 3. MONITOR: observa os pinos, registra palavras (filas 1 e 2) e checa protocolo
// -----------------------------------------------------------------------------
module tb_monitor #(
    parameter int DATA_W = 16,
    parameter int BLOCK  = 16
)(
    input  logic              clk,
    input  logic              rst_n,
    input  logic              in_valid,
    input  logic [DATA_W-1:0] in_data,
    input  logic              in_ready,
    input  logic              out_req,
    input  logic [DATA_W-1:0] out_data,
    input  logic              out_ack,
    output int                mon_fail
);
    int                in_cnt, req_cnt;
    int                phase;      // 0 livre, 1 REQ, 2 REQ+ACK, 3 ACK (REQ já caiu)
    logic              prev_req, prev_ack;
    logic [DATA_W-1:0] hs_data;

    initial begin
        mon_fail = 0;
        $q_clear(1);
        $q_clear(2);
    end

    task automatic violation(input string msg);
        mon_fail++;
        $display("[FAIL] t=%0t %s", $time, msg);
    endtask

    // Durante o reset: nenhuma saída pode estar ativa
    always @(negedge clk) begin
        if (!rst_n) begin
            if (in_ready === 1'b1) violation("IN_READY ativo durante o reset");
            if (out_req  === 1'b1) violation("REQ ativo durante o reset");
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_cnt   <= 0;
            req_cnt  <= 0;
            phase    <= 0;
            prev_req <= 1'b0;
            prev_ack <= 1'b0;
        end else begin
            prev_req <= out_req;
            prev_ack <= out_ack;

            // Entrada: palavra aceita
            if (in_valid && in_ready) begin
                $q_push(1, in_data);
                in_cnt <= in_cnt + 1;
            end
            if (in_cnt >= BLOCK && in_ready)
                violation("IN_READY voltou a 1 depois de 16 palavras");

            // Saída: nova palavra quando REQ sobe
            if (out_req && !prev_req) begin
                // REQ subiu entre a amostra anterior e esta: o ACK tinha de estar baixo antes
                if (prev_ack) violation("REQ subiu com ACK ainda alto");
                $q_push(2, out_data);
                req_cnt <= req_cnt + 1;
                if (req_cnt >= BLOCK) violation("mais de 16 REQs no mesmo reset");
                hs_data <= out_data;
                phase   <= 1;
            end

            // Bundled-data: dado estável do REQ subir até o ACK cair
            if (phase != 0 && out_data !== hs_data)
                violation("DATA mudou durante o handshake REQ/ACK");

            case (phase)
                1: if (out_ack) phase <= 2;
                   else if (!out_req) begin
                       violation("REQ caiu antes do ACK (handshake de 4 fases violado)");
                       phase <= 0;
                   end
                2: if (!out_req) phase <= 3;
                3: if (!out_ack) phase <= 0;
                default: ;
            endcase
        end
    end
endmodule

// -----------------------------------------------------------------------------
// 4. CHECKER (Scoreboard): compara palavras e transações com $golden_sender
// -----------------------------------------------------------------------------
module tb_checker #(
    parameter int DATA_W = 16
)(
    input  logic clk,
    input  logic rst_n,
    output int   pass_count,
    output int   fail_count,
    output int   n_abort
);
    int d, r0, r1, t_id, t_abort, t_in, t_out, n_in, n_out;

    initial begin
        pass_count = 0;
        fail_count = 0;
        n_abort    = 0;
        $q_clear(3);
        $golden_sender(0, 0, r0, r1);
    end

    // Reset do modelo a cada reset do DUV (o placar é mantido)
    always @(negedge rst_n) $golden_sender(0, 0, r0, r1);

    always @(negedge clk) begin
        while (!$q_empty(1)) begin
            $q_pop(1, d);
            $golden_sender(1, d, r0, r1);
            if (r0) pass_count++;
            else begin
                fail_count++;
                $display("[FAIL] t=%0t palavra %h aceita além do limite de 16", $time, d[DATA_W-1:0]);
            end
        end
        while (!$q_empty(2)) begin
            $q_pop(2, d);
            $golden_sender(2, d, r0, r1);
            if (r1 && r0[DATA_W-1:0] === d[DATA_W-1:0]) pass_count++;
            else begin
                fail_count++;
                $display("[FAIL] t=%0t REQ/ACK enviou %h, esperado %h (havia palavra: %0d)",
                         $time, d[DATA_W-1:0], r0[DATA_W-1:0], r1);
            end
        end
        while (!$q_empty(3)) begin
            $q_pop(3, t_id, t_abort, t_in, t_out);
            $golden_sender(3, 0, n_in, n_out);
            if (t_abort) begin
                n_abort++;
                $display("  txn %2d: abortada por reset (palavras parciais já conferidas)", t_id);
            end else if (n_in == t_in && n_out == t_out) begin
                pass_count++;
                $display("  txn %2d: OK (in=%0d out=%0d)", t_id, n_in, n_out);
            end else begin
                fail_count++;
                $display("[FAIL] txn %2d: in=%0d out=%0d, esperado in=%0d out=%0d",
                         t_id, n_in, n_out, t_in, t_out);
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
    logic              in_valid, in_ready, out_req, out_ack, done;
    logic [DATA_W-1:0] in_data, out_data;
    int drv_fail, mon_fail, pass_count, fail_count, n_abort, n_txn;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    tb_generator u_generator ();
    tb_driver  #(.DATA_W(DATA_W), .BLOCK(DEPTH)) u_driver  (.*);

    valid_ready_m2s_t valid_ready_in_m2s;
    valid_ready_s2m_t valid_ready_in_s2m;
    req_ack_m2s_t     req_ack_out_m2s;
    req_ack_s2m_t     req_ack_out_s2m;

    assign valid_ready_in_m2s.valid = in_valid;
    assign valid_ready_in_m2s.data  = in_data;
    assign in_ready                 = valid_ready_in_s2m.ready;
    assign out_req                  = req_ack_out_m2s.req;
    assign out_data                 = req_ack_out_m2s.data;
    assign req_ack_out_s2m.ack      = out_ack;

    sender #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) duv (
        .clk                (clk),
        .rst_n              (rst_n),
        .valid_ready_in_m2s (valid_ready_in_m2s),
        .valid_ready_in_s2m (valid_ready_in_s2m),
        .req_ack_out_m2s    (req_ack_out_m2s),
        .req_ack_out_s2m    (req_ack_out_s2m)
    );

    tb_monitor #(.DATA_W(DATA_W), .BLOCK(DEPTH)) u_monitor (.*);
    tb_checker #(.DATA_W(DATA_W)) u_checker (.*);

    int total_fail;

    initial begin
        $dumpfile("SIM/tb_sender.vcd");
        $dumpvars(0, tb_sender);

        wait (done === 1'b1);
        repeat (3) @(negedge clk);

        total_fail = fail_count + mon_fail + drv_fail;
        $display("\nTransações: %0d (%0d abortadas por reset)", n_txn, n_abort);
        $display("Checagens do scoreboard: PASS=%0d, FAIL=%0d", pass_count, fail_count);
        $display("Violações de protocolo: %0d | Falhas do Driver: %0d", mon_fail, drv_fail);
        $display("Resumo: PASS=%0d, FAIL=%0d", pass_count, total_fail);
        if (total_fail == 0) $display("TESTBENCH PASSED");
        else                 $display("TESTBENCH FAILED");
        $finish;
    end

    // Proteção contra travamento
    initial begin
        #20ms;
        $display("[FAIL] timeout global da simulação");
        $display("TESTBENCH FAILED");
        $finish;
    end
endmodule
