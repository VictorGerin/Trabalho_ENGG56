# Trabalho_ENGG56 — FIFO CDC em BRAM com Máquinas de Moore

Sistema de comunicação assíncrona entre dois domínios de clock (`clk_a` e `clk_b`) utilizando **Sender** e **Receiver** baseados em **BRAM (`16 x 16 bits`)**, máquinas de estados de **Moore** em SystemVerilog e verificação com modelos ouro comportamentais em **C via VPI** (Icarus Verilog).

---

## 1. Arquitetura Geral (`RTL/top.sv` e `RTL/interfaces.sv`)

O módulo `top` integra o `sender` (`clk_a`) e o `receiver` (`clk_b`) através do barramento `REQ/ACK` e implementa a **Interface de Reset**:

- **Reset Bridge**: ativação assíncrona (`negedge rst_n`) e desativação síncrona por 2 flip-flops em cada domínio, gerando `rst_n_sender` (`clk_a`) e `rst_n_receiver` (`clk_b`).
- **Barramentos (`RTL/interfaces.sv`)**: definidos com `typedef struct packed` para agrupar os sinais por direção (`m2s` / `s2m`):
  - `valid_ready_in_*`: `valid`, `data [15:0]`, `ready` (entrada do `sender`).
  - `req_ack_*`: `req`, `data [15:0]`, `ack` (interconexão `sender` ↔ `receiver`).
  - `rx_out_*`: `rx_done`, `data_out [15:0]`, `out_valid`, `out_done`, `out_ready` (saída do `receiver`).

---

## 2. Sender (`RTL/sender/`)

Opera no domínio `clk_a` como uma FIFO síncrona na escrita e assíncrona na leitura:

- **`fsm_entrada_moore.sv` (`VALID / READY`)**: aceita 1 palavra por ciclo quando `valid && ready` e há espaço (`next_count < DEPTH`), gerando `inc` e `wr_en` para gravar na BRAM.
- **`fsm_saida_moore.sv` (`REQ / ACK` 4 fases)**: lê da BRAM quando `count > 0`, mantém `req = 1` e `data` estável até receber `ack = 1` (após sincronizador de 2 FFs em `sender.sv`), depois aguarda `ack = 0` (`RD_WAIT_ACK_LOW`) e gera `dec` para avançar `rd_ptr`.
- **BRAM e Contadores (`sender.sv`)**: memória `16 x 16 bits` com `wr_ptr`, `rd_ptr`, `count` e `next_count` combinacional (`+1`, `-1` ou manter).

---

## 3. Receiver (`RTL/receiver/`)

Opera no domínio `clk_b` em modo **store-and-forward** para blocos de **16 palavras**:

- **`fsm_rx_entrada_moore.sv` (`REQ / ACK` 4 fases)**: recebe `req` após sincronizador de 2 FFs em `receiver.sv`, grava `data` na BRAM, responde com `ack = 1` até `req == 0` e, ao completar 16 palavras, ativa `rx_done = 1` até o fim da drenagem (`out_done == 1`).
- **`fsm_rx_saida_moore.sv` (`VALID / READY`)**: ao detectar `rx_done == 1`, pré-carrega a 1ª palavra em `data_out` e ativa `out_valid = 1`; avança `rd_ptr` a cada `out_ready == 1` e gera o pulso `out_done = 1` ao concluir as 16 palavras.

---

## 4. Testbenches e Modelos Ouro VPI (`SIM/`)

Todos os testbenches seguem a metodologia **IP Brasil** (`Generator -> Driver -> DUV -> Monitor -> Checker`) com modelos ouro comportamentais em C via VPI:

- **Sistema Completo (`SIM/tb_top.sv` + `SIM/golden_top.c`)**: valida a transferência ponta a ponta em 8 cenários (clocks iguais em fase/defasados, `A > B`, `B > A`, `A >> B`, `B >> A`, `valid` lento e rajada + desaceleração) e gera waveform em `SIM/tb_top.vcd`.
- **Sender (`SIM/sender/`)**: `tb_sender.sv` (`golden_sender.c`), `tb_fsm_entrada_moore.sv` (`golden_entrada.c`), `tb_fsm_saida_moore.sv` (`golden_saida.c`).
- **Receiver (`SIM/receiver/`)**: `tb_receiver.sv` (`golden_receiver.c`), `tb_fsm_rx_entrada_moore.sv` (`golden_rx_entrada.c`), `tb_fsm_rx_saida_moore.sv` (`golden_rx_saida.c`).

### Como Executar

```bash
make run_top        # Sistema completo (Sender + Receiver + Reset Bridge)
make run_sender     # Sender completo
make run_receiver   # Receiver completo
make run_rx_entrada # FSM de entrada do Receiver
make run_rx_saida   # FSM de saída do Receiver
make clean          # Remove arquivos temporários (.vpi, .o, .vvp, .vcd)
```
