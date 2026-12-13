# Trabalho ENGG56 (UFBA) — Comunicação Assíncrona CDC (Single Die)

Circuito integrado único (*single die*) em SystemVerilog sintetizável com dois domínios de clock assíncronos (`CLK_A` no **Sender** e `CLK_B` no **Receiver**), transferindo blocos de **16 palavras de 16 bits** por reset via protocolo **REQ/ACK de 4 fases** (*bundled-data*) com sincronizadores de 2 flip-flops nos sinais de controle.

---

## 1. Arquitetura Geral (`RTL/top.sv`)

O `top.sv` expõe as portas planas da especificação (`CLK_A`, `CLK_B`, `RST_N`, `DATA_IN`, `IN_VALID`, `IN_READY`, `RX_DONE`, `DATA_OUT`, `OUT_VALID`, `OUT_READY`, `OUT_DONE`) e instancia:

- **Reset bridges por domínio:** *assertion* assíncrona (`negedge RST_N`) e *deassertion* síncrona com 2 estágios em `CLK_A` (`rst_n_sender_ctrl` / `rst_n_sender_dp`) e em `CLK_B` (`rst_n_receiver_ctrl` / `rst_n_receiver_dp`), com FF final duplicado para reduzir o *fanout* do reset.
- **Sender (`RTL/sender/sender.sv`):** domínio `CLK_A`. Recebe 16 palavras via `VALID/READY`, armazena em FIFO 16×16 (`bram`, sintetizada como banco de registradores) e transmite via `REQ/ACK` de 4 fases (`link_req`, `link_data`, `link_ack`), sincronizando `out_ack` com 2 FFs (`out_ack_sync`).
- **Receiver (`RTL/receiver/receiver.sv`):** domínio `CLK_B`. Sincroniza `in_req` com 2 FFs (`in_req_sync`), recebe as 16 palavras via `REQ/ACK` na sua FIFO 16×16, sinaliza `RX_DONE` ao concluir o bloco e drena as 16 palavras via `VALID/READY`, encerrando com pulso de `OUT_DONE`.

Ambos os blocos seguem a mesma arquitetura simétrica com separação entre **caminho de dados (*datapath*)** e **unidade de controle (FSMs de Moore)**:
- O *datapath* (`sender.sv` e `receiver.sv`) concentra a memória 16×16, ponteiros `wr_ptr`/`rd_ptr` (`+ 1'b1`), contador `count`/`next_count` (`always_comb` + `case ({wr_en, rd_en})`), pré-busca combinacional (`eff_rd_addr`) e registrador de saída (`out_data` / `data_out` carregado por `load_data`).
- As 4 FSMs são puramente de controle (sem barramento de dados).

---

## 2. Máquinas de Estado (FSMs de Moore)

### 2.1 Sender — Entrada (`RTL/sender/fsm_entrada_moore.sv`)

Aceita exatamente `DEPTH = 16` palavras por ciclo de reset (`wr_total` incrementa a cada `wr_en` e zera no reset).

| Estado Atual | Condição de Transição | Próximo Estado |
|---|---|---|
| `WR_IDLE` (reset) | Próxima borda de `clk` | `WR_ACCEPT` |
| `WR_ACCEPT` | `wr_en && (wr_total == DEPTH - 1)` (16ª palavra) | `WR_DONE` |
| `WR_ACCEPT` | Caso contrário | `WR_ACCEPT` |
| `WR_DONE` | Permanece até o próximo reset | `WR_DONE` |

**Saída de Moore pura:** (`wr_en = in_ready && in_valid` fica no *datapath* em `sender.sv`)

| Estado | `in_ready` |
|---|---|
| `WR_IDLE` | `0` |
| `WR_ACCEPT` | `1` |
| `WR_DONE` | `0` |

---

### 2.2 Sender — Saída (`RTL/sender/fsm_saida_moore.sv`)

Protocolo `REQ/ACK` de 4 fases. `rd_en = (state == RD_REQ) && out_ack_sync && (count > 0)`.

| Estado Atual | Condição de Transição | Próximo Estado | `load_data` |
|---|---|---|---|
| `RD_IDLE` (reset) | `wr_done && (count > 0)` | `RD_REQ` | `1` |
| `RD_IDLE` | `count == 0` | `RD_IDLE` | `0` |
| `RD_REQ` | `rd_en` (`out_ack_sync && count > 0`) | `RD_WAIT_ACK_LOW` | `0` |
| `RD_REQ` | `!rd_en` | `RD_REQ` | `0` |
| `RD_WAIT_ACK_LOW` | `!out_ack_sync && (count > 0)` | `RD_REQ` | `1` |
| `RD_WAIT_ACK_LOW` | `!out_ack_sync && (count == 0)` | `RD_IDLE` | `0` |
| `RD_WAIT_ACK_LOW` | `out_ack_sync` | `RD_WAIT_ACK_LOW` | `0` |

**Saída de Moore:**

| Estado | `out_req` |
|---|---|
| `RD_IDLE` | `0` |
| `RD_REQ` | `1` |
| `RD_WAIT_ACK_LOW` | `0` |

---

### 2.3 Receiver — Entrada (`RTL/receiver/fsm_rx_entrada_moore.sv`)

Recebe 16 palavras via `REQ/ACK` de 4 fases (usando `in_req_sync` após sincronizador de 2 FFs).

| Estado Atual | Condição de Transição | Próximo Estado |
|---|---|---|
| `RX_WAIT_REQ` (reset) | `in_req_sync && (count < DEPTH)` | `RX_WRITE` |
| `RX_WAIT_REQ` | Caso contrário | `RX_WAIT_REQ` |
| `RX_WRITE` | Incondicional (1 ciclo) | `RX_ACK` |
| `RX_ACK` | `!in_req_sync && (count == DEPTH)` | `RX_DONE_ST` |
| `RX_ACK` | `!in_req_sync && (count < DEPTH)` | `RX_WAIT_REQ` |
| `RX_ACK` | `in_req_sync` | `RX_ACK` |
| `RX_DONE_ST` | Permanece até o próximo reset | `RX_DONE_ST` |

**Saídas de Moore:**

| Estado | `in_ack` | `wr_en` | `rx_done` |
|---|---|---|---|
| `RX_WAIT_REQ` | `0` | `0` | `0` |
| `RX_WRITE` | `0` | `1` | `0` |
| `RX_ACK` | `1` | `0` | `0` |
| `RX_DONE_ST` | `0` | `0` | `1` |

---

### 2.4 Receiver — Saída (`RTL/receiver/fsm_rx_saida_moore.sv`)

Drena as 16 palavras via `VALID/READY` após `rx_done`. `rd_en = (state == TX_VALID) && out_ready && (count > 0)`.

| Estado Atual | Condição de Transição | Próximo Estado | `load_data` |
|---|---|---|---|
| `TX_IDLE` (reset) | `rx_done && (count > 0)` | `TX_VALID` | `1` |
| `TX_IDLE` | Caso contrário | `TX_IDLE` | `0` |
| `TX_VALID` | `rd_en && (count == 1)` (última palavra) | `TX_DONE` | `0` |
| `TX_VALID` | `rd_en && (count > 1)` | `TX_VALID` | `1` |
| `TX_VALID` | `!rd_en` | `TX_VALID` | `0` |
| `TX_DONE` | Incondicional (pulso de 1 ciclo) | `TX_IDLE` | `0` |

**Saídas de Moore:**

| Estado | `out_valid` | `out_done` |
|---|---|---|
| `TX_IDLE` | `0` | `0` |
| `TX_VALID` | `1` | `0` |
| `TX_DONE` | `0` | `1` |

---

## 3. Estrutura de Diretórios

```
RTL/
├── top.sv
├── sender/
│   ├── sender.sv
│   ├── fsm_entrada_moore.sv
│   └── fsm_saida_moore.sv
└── receiver/
    ├── receiver.sv
    ├── fsm_rx_entrada_moore.sv
    └── fsm_rx_saida_moore.sv

SIM/
├── common/                        # Infraestrutura VPI compartilhada
│   ├── vpi_queue.c                # Filas VPI ($q_push, $q_pop, $q_empty, $q_clear)
│   ├── vpi_helper.c               # RNG VPI ($rnd_seed, $rnd_u32, $rnd_range)
│   └── vpi_rng.h                  # xorshift32 com fluxos independentes
├── sender/
│   ├── tb_fsm_entrada/            # tb_fsm_entrada_moore.sv, gen_fsm_entrada.c, golden_entrada.c
│   ├── tb_fsm_saida/              # tb_fsm_saida_moore.sv, gen_fsm_saida.c, golden_saida.c
│   └── tb_sender/                 # tb_sender.sv, gen_sender.c, golden_sender.c
├── receiver/
│   ├── tb_fsm_rx_entrada/         # tb_fsm_rx_entrada_moore.sv, gen_fsm_rx_entrada.c, golden_rx_entrada.c
│   ├── tb_fsm_rx_saida/           # tb_fsm_rx_saida_moore.sv, gen_fsm_rx_saida.c, golden_rx_saida.c
│   └── tb_receiver/               # tb_receiver.sv, gen_receiver.c
└── tb_top/                        # tb_top.sv, gen_top.c
```

---

## 4. Verificação e Simulação (Icarus Verilog + VPI)

Os testbenches de unidade e bloco seguem a arquitetura de **2 filas VPI**:
- **Fila 0 (`Generator → Driver`):** descritores de transação gerados em C (casos dirigidos + aleatórios reproduzíveis por `+NRAND` e `+SEED`).
- **Fila 1 (`Monitor → Checker`):** amostras/eventos observados exclusivamente nos pinos do DUV, conferidos por modelos de referência em C ou scoreboard + checagem de protocolo.

### Comandos

```bash
make run                                            # Executa todos os 7 testbenches
make run_sender PLUSARGS="+NRAND=500 +SEED=42"      # Exemplo com plusargs customizados
make run_receiver PLUSARGS="+NRAND=500 +SEED=42"
make clean                                          # Remove .vpi, .o, .vvp e .vcd
```

Alvos individuais: `run_entrada`, `run_saida`, `run_sender`, `run_rx_entrada`, `run_rx_saida`, `run_receiver`, `run_top`.

### Resultados (`make clean && make run`, seed padrão `12648430`)

| Alvo | Transações | Abortadas por reset | Checagens (PASS) | Falhas (FAIL) |
|---|---:|---:|---:|---:|
| `run_entrada` | 115 (15 dir. + 100 rand.) | 29 | 8120 | 0 |
| `run_saida` | 113 (13 dir. + 100 rand.) | 31 | 8940 | 0 |
| `run_sender` | 235 (35 dir. + 200 rand.) | 65 | 6720 | 0 |
| `run_rx_entrada` | 115 (15 dir. + 100 rand.) | 28 | 13225 | 0 |
| `run_rx_saida` | 113 (13 dir. + 100 rand.) | 28 | 6659 | 0 |
| `run_receiver` | 118 (18 dir. + 100 rand.) | 28 | 1651 | 0 |
| `run_top` | 68 (18 dir. + 50 rand.) | 12 | 994 | 0 |

---

## 5. Implementação Física (OpenROAD / ORFS)

Os arquivos de configuração física ficam em `PHYSICAL/`:
- `top_nangate45.sdc` e `top_sky130hd.sdc`: restrições CDC com `CLK_A = 10 ns` (100 MHz), `CLK_B = 16 ns` (62,5 MHz), `set_clock_groups -asynchronous`, `set_false_path` em `RST_N`, `input`/`output` delays de 2,0 ns, `set_driving_cell` e `set_load` dinâmico (`get_property [get_lib_pins ...] capacitance`).
- `io_constraints.tcl`: clocks e reset na borda inferior, interface Sender (`CLK_A`) à esquerda e Receiver (`CLK_B`) à direita.
- `config_nangate45.mk`, `config_sky130hd.mk` e `Makefile.physical`.

### Comandos

```bash
make -C PHYSICAL -f Makefile.physical PLATFORM=nangate45 finish
make -C PHYSICAL -f Makefile.physical PLATFORM=sky130hd  finish
make -C PHYSICAL -f Makefile.physical PLATFORM=nangate45 gui
```

### Comparativo Final (`nangate45` vs `sky130hd`)

| Métrica | `nangate45` (45 nm) | `sky130hd` (130 nm) |
|---|---:|---:|
| **Configuração de área** | `UTIL=88%`, `DENSITY=0.95`, `MARGIN=2 µm` | `UTIL=85%`, `ABC_AREA=1`, `MARGIN=3 µm` |
| **Área do Die (µm²)** | **6.574,8** | **30.916,2** |
| **Utilização final** | 91,5% | 95,2% |
| **Células padrão** | 2.533 | 2.504 |
| **Frequência máx. `CLK_A` ($f_{\max}$)** | **420,52 MHz** ($T_{\min} = 2{,}38$ ns) | **236,16 MHz** ($T_{\min} = 4{,}23$ ns) |
| **Frequência máx. `CLK_B` ($f_{\max}$)** | **407,36 MHz** ($T_{\min} = 2{,}45$ ns) | **193,37 MHz** ($T_{\min} = 5{,}17$ ns) |
| **Setup WNS (ns)** | +7,62 | +5,77 |
| **Comprimento de fios (µm)** | 25.419 | 67.381 |
| **Erros de DRC** | **0** | **0** |
| **Violações Setup / Hold / Slew / Cap** | **0 / 0 / 0 / 0** | **0 / 0 / 0 / 0** |
| **Potência total (mW)** | 1,17 | 4,98 |
| **Relatórios salvos** | `PHYSICAL/relatorios/nangate45/` | `PHYSICAL/relatorios/sky130hd/` |
