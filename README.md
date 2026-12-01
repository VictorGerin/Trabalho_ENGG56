# FIFO BRAM com FSMs de Moore

Projeto em Verilog organizado nas pastas `RTL/` e `SIM/`:

- `RTL/`
  - `fsm_entrada_moore.v`: máquina de Moore de 2 estados (`WR_ACCEPT` / `WR_FULL`) para o barramento `VALID` / `READY`.
  - `fsm_saida_moore.v`: máquina de Moore de 2 estados (`RD_IDLE` / `RD_REQ`) para o barramento `REQ` / `ACK`.
  - `sender.v`: módulo de topo com memória BRAM (`16 x 16 bits`), ponteiros `wr_ptr` / `rd_ptr`, contador `count` e lógica combinacional (`+1`, `-1`, manter).
- `SIM/`
  - Pasta reservada para os testbenches (TBs).
