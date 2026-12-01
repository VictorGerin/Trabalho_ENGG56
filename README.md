# Trabalho_ENGG56 — FIFO CDC em BRAM com Máquinas de Moore

Sistema de comunicação assíncrona entre dois domínios de clock (`clk_a` e `clk_b`) utilizando **Sender** e **Receiver** baseados em **BRAM (`16 x 16 bits`)**, máquinas de estados de **Moore** em SystemVerilog e verificação com modelos ouro comportamentais em **C via VPI** (Icarus Verilog).

---

## 1. Arquitetura Geral (`RTL/top.sv` e `RTL/interfaces.sv`)

O módulo `top` integra o `sender` (`clk_a`) e o `receiver` (`clk_b`) através do barramento `REQ/ACK` e implementa a **Interface de Reset**.

**Portas do `top` (nomes da especificação):** `CLK_A`, `CLK_B`, `RST_N` (ativo baixo), `DATA_IN[15:0]`, `IN_VALID`, `IN_READY`, `RX_DONE`, `DATA_OUT[15:0]`, `OUT_VALID`, `OUT_READY`, `OUT_DONE`. Internamente as portas são ligadas aos barramentos em struct descritos abaixo.


- **Reset Bridge**: ativação assíncrona (`negedge RST_N`) e desativação síncrona por 2 flip-flops em cada domínio, gerando `rst_n_sender` (`clk_a`) e `rst_n_receiver` (`clk_b`).
- **Barramentos internos (`RTL/interfaces.sv`)**: definidos com `typedef struct packed` para agrupar os sinais por direção (`m2s` / `s2m`):
  - `valid_ready_in_*`: `valid`, `data [15:0]`, `ready` (entrada do `sender`).
  - `req_ack_*`: `req`, `data [15:0]`, `ack` (interconexão `sender` ↔ `receiver`).
  - `rx_out_*`: `rx_done`, `data_out [15:0]`, `out_valid`, `out_done`, `out_ready` (saída do `receiver`).

---

## 2. Sender (`RTL/sender/`)

Opera no domínio `clk_a` como uma FIFO síncrona na escrita e assíncrona na leitura:

- **`fsm_entrada_moore.sv` (`VALID / READY`)**: aceita 1 palavra por ciclo quando `valid && ready`, gerando `inc` e `wr_en` para gravar na BRAM. Após o reset fica 1 ciclo em `WR_IDLE` (`ready = 0`, nada é aceito durante o reset). Aceita **exatamente 16 palavras por reset** (contador `wr_total`): após a 16ª vai para `WR_DONE` e mantém `ready = 0` até o próximo reset.
- **`fsm_saida_moore.sv` (`REQ / ACK` 4 fases)**: lê da BRAM quando `count > 0`, mantém `req = 1` e `data` estável até receber `ack = 1` (após sincronizador de 2 FFs em `sender.sv`), depois aguarda `ack = 0` (`RD_WAIT_ACK_LOW`) e gera `dec` para avançar `rd_ptr`.
- **BRAM e Contadores (`sender.sv`)**: memória `16 x 16 bits` com `wr_ptr`, `rd_ptr`, `count` e `next_count` combinacional (`+1`, `-1` ou manter).

---

## 3. Receiver (`RTL/receiver/`)

Opera no domínio `clk_b` em modo **store-and-forward** para blocos de **16 palavras**:

- **`fsm_rx_entrada_moore.sv` (`REQ / ACK` 4 fases)**: recebe `req` após sincronizador de 2 FFs em `receiver.sv`, grava `data` na BRAM, responde com `ack = 1` até `req == 0` e, ao completar 16 palavras, ativa `rx_done = 1`, que **permanece ativo até o reset** (especificação 3.4).
- **`fsm_rx_saida_moore.sv` (`VALID / READY`)**: ao detectar `rx_done == 1`, pré-carrega a 1ª palavra em `data_out` e ativa `out_valid = 1`; avança `rd_ptr` a cada `out_ready == 1` e gera o pulso `out_done = 1` ao concluir as 16 palavras.

---

## 4. Máquinas de Estados (Moore)

### 4.1 Sender

#### 4.1.1 Sender — Entrada (`RTL/sender/fsm_entrada_moore.sv`)

**Tabela de Transições**

| Estado Atual | Condição | Próximo Estado |
|---|---|---|
| `WR_IDLE` (reset) | Incondicional | `WR_ACCEPT` |
| `WR_ACCEPT` | `valid_ready_in_m2s.valid && (wr_total == DEPTH-1)` (16ª palavra) | `WR_DONE` |
| `WR_ACCEPT` | Caso contrário | `WR_ACCEPT` |
| `WR_DONE` | Incondicional (aguarda reset) | `WR_DONE` |

**Tabela de Saídas (Moore)**

| Estado | `valid_ready_in_s2m.ready` |
|---|---|
| `WR_IDLE` | `0` |
| `WR_ACCEPT` | `1` |
| `WR_DONE` | `0` |

*(Sinais de controle: `inc = (state == WR_ACCEPT) && valid_ready_in_m2s.valid`, `wr_en = inc`; `wr_total` incrementa a cada `inc` e zera no reset.)*

---

#### 4.1.2 Sender — Saída (`RTL/sender/fsm_saida_moore.sv`)

**Tabela de Transições**

| Estado Atual | Condição | Próximo Estado |
|---|---|---|
| `RD_IDLE` | `count > 0` | `RD_REQ` |
| `RD_IDLE` | `count == 0` | `RD_IDLE` |
| `RD_REQ` | `dec` (`req_ack_out_s2m_sync.ack && count > 0`) | `RD_WAIT_ACK_LOW` |
| `RD_REQ` | `!dec` | `RD_REQ` |
| `RD_WAIT_ACK_LOW` | `!req_ack_out_s2m_sync.ack && (count > 0)` | `RD_REQ` |
| `RD_WAIT_ACK_LOW` | `!req_ack_out_s2m_sync.ack && (count == 0)` | `RD_IDLE` |
| `RD_WAIT_ACK_LOW` | `req_ack_out_s2m_sync.ack` | `RD_WAIT_ACK_LOW` |

**Tabela de Saídas (Moore)**

| Estado | `req_ack_out_m2s.req` |
|---|---|
| `RD_IDLE` | `0` |
| `RD_REQ` | `1` |
| `RD_WAIT_ACK_LOW` | `0` |

*(Sinais de controle: `load_data` / `rd_en` carrega `out_data_reg <= bram_rd_data` na transição para `RD_REQ`; `dec` avança `rd_ptr` quando `req_ack_out_s2m_sync.ack && count > 0` em `RD_REQ`.)*

---

### 4.2 Receiver

#### 4.2.1 Receiver — Entrada (`RTL/receiver/fsm_rx_entrada_moore.sv`)

**Tabela de Transições**

| Estado Atual | Condição | Próximo Estado |
|---|---|---|
| `RX_WAIT_REQ` | `req_ack_in_m2s_sync.req && (count < DEPTH)` | `RX_WRITE` |
| `RX_WAIT_REQ` | Caso contrário | `RX_WAIT_REQ` |
| `RX_WRITE` | Incondicional | `RX_ACK` |
| `RX_ACK` | `!req_ack_in_m2s_sync.req && (count == DEPTH)` | `RX_DONE_ST` |
| `RX_ACK` | `!req_ack_in_m2s_sync.req && (count < DEPTH)` | `RX_WAIT_REQ` |
| `RX_ACK` | `req_ack_in_m2s_sync.req` | `RX_ACK` |
| `RX_DONE_ST` | Incondicional (aguarda reset) | `RX_DONE_ST` |

**Tabela de Saídas (Moore)**

| Estado | `req_ack_in_s2m.ack` | `wr_en` | `rx_done` |
|---|---|---|---|
| `RX_WAIT_REQ` | `0` | `0` | `0` |
| `RX_WRITE` | `0` | `1` | `0` |
| `RX_ACK` | `1` | `0` | `0` |
| `RX_DONE_ST` | `0` | `0` | `1` |

---

#### 4.2.2 Receiver — Saída (`RTL/receiver/fsm_rx_saida_moore.sv`)

**Tabela de Transições**

| Estado Atual | Condição | Próximo Estado |
|---|---|---|
| `TX_IDLE` | `rx_done && (count > 0)` | `TX_VALID` |
| `TX_IDLE` | Caso contrário | `TX_IDLE` |
| `TX_VALID` | `dec && (count == 1)` | `TX_DONE` |
| `TX_VALID` | Caso contrário | `TX_VALID` |
| `TX_DONE` | Incondicional | `TX_IDLE` |

**Tabela de Saídas (Moore)**

| Estado | `out_valid` | `out_done` |
|---|---|---|
| `TX_IDLE` | `0` | `0` |
| `TX_VALID` | `1` | `0` |
| `TX_DONE` | `0` | `1` |

---

## 5. Testbenches e Modelos Ouro VPI (`SIM/`)

Todos os testbenches seguem a metodologia **CI-Brasil** (`Generator -> Driver -> DUV -> Monitor -> Checker`) com modelos ouro comportamentais em C via VPI:

- **Sistema Completo (`SIM/tb_top.sv` + `SIM/golden_top.c`)**: valida a transferência ponta a ponta em 8 cenários (clocks iguais em fase/defasados, `A > B`, `B > A`, `A >> B`, `B >> A`, `valid` lento e rajada + desaceleração) e gera waveform em `SIM/tb_top.vcd`.
- **Sender (`SIM/sender/`)**: `tb_sender.sv` (`golden_sender.c`), `tb_fsm_entrada_moore.sv` (`golden_entrada.c`), `tb_fsm_saida_moore.sv` (`golden_saida.c`).
- **Receiver (`SIM/receiver/`)**: `tb_receiver.sv` (`golden_receiver.c`), `tb_fsm_rx_entrada_moore.sv` (`golden_rx_entrada.c`), `tb_fsm_rx_saida_moore.sv` (`golden_rx_saida.c`).

### Testbench do Sender por transação (`SIM/sender/tb_sender.sv`)

Cada item da fila VPI 0 descreve uma **transação completa** (bloco de 16 palavras começando com reset). O Driver gera os sinais a partir do descritor; o Checker compara as palavras que entraram (`valid && ready`) com as que saíram no REQ/ACK usando o modelo ouro `$golden_sender` (nível de transação).

| Campo do descritor | Significado |
|---|---|
| `n_words` | Palavras que o Driver tenta enviar (>16 testa o bloqueio) |
| `data_mode`, `seed` | Padrão de dados: INC, RAND, 0x0000, 0xFFFF, 0xAAAA/0x5555, walking-1, walking-0 |
| `in_gap_min/max` | Ciclos sem VALID entre palavras |
| `ack_rise_min/max`, `ack_fall_min/max` | Atraso do ACK para subir/cair (emula o Receiver) |
| `ack_hold` | Segura o ACK até N palavras entrarem (16 = memória cheia) |
| `rst_point`, `rst_arg`, `rst_len` | Reset no meio (captura, REQ alto, ACK alto, esperando ACK cair, após o fim) e duração |
| `spurious_ack`, `valid_at_rst`, `noise` | ACK falso sem REQ, VALID alto no reset, ruído em `DATA_IN` fora do handshake |

**Generator em C (`SIM/sender/gen_sender.c`, via VPI):** o módulo `tb_generator` só chama `$gen_sender_init(nrand, seed)` e `$gen_sender_next(ok, campos...)` e coloca cada descritor na fila 0. O C fornece os 35 casos dirigidos e depois `nrand` casos aleatórios com restrições (ex.: reset com REQ alto exige atraso de ACK ≥ 3; ACK falso e VALID no reset não ocorrem juntos).

**VPI Helper (`SIM/vpi_helper.c` + `SIM/vpi_rng.h`):** gerador pseudoaleatório xorshift32 com 8 fluxos independentes, usado pelo Driver: `$rnd_seed(fluxo, semente)`, `$rnd_u32(fluxo)`, `$rnd_range(fluxo, min, max)`. O Generator usa o mesmo gerador, então a mesma semente reproduz a mesma simulação.

**Execução:** `make run_sender` (35 dirigidos + 200 aleatórios) ou `make run_sender PLUSARGS="+NRAND=1000 +SEED=42"`.

**Casos dirigidos (35 transações):** nominal; entrada rápida/ACK lento e vice-versa; memória cheia; 4 aleatórios; ACK mínimo e muito lento; 17 e 20 palavras; VALID no reset; 5 padrões de dados; ruído; reset em 5 pontos da transação; reset curto (1 ns) e longo; transações consecutivas; ACK falso; ACK demorando a cair.

**Verificações do Monitor:** dado estável do REQ↑ até o ACK↓ (*bundled-data*), ordem das 4 fases, REQ não sobe com ACK alto, no máximo 16 REQs, `IN_READY` baixo depois de 16 palavras e durante o reset.

### Como Executar

```bash
make run_top        # Sistema completo (Sender + Receiver + Reset Bridge)
make run_sender     # Sender completo
make run_receiver   # Receiver completo
make run_rx_entrada # FSM de entrada do Receiver
make run_rx_saida   # FSM de saída do Receiver
make clean          # Remove arquivos temporários (.vpi, .o, .vvp, .vcd)
```
