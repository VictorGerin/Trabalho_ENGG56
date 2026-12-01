# FIFO BRAM com FSMs de Moore

Projeto em Verilog dividido em 3 módulos:

- `fsm_entrada_moore.v`: máquina de Moore de 2 estados (`WR_ACCEPT` / `WR_FULL`) para o barramento `VALID` / `READY`.
- `fsm_saida_moore.v`: máquina de Moore de 2 estados (`RD_IDLE` / `RD_REQ`) para o barramento `REQ` / `ACK`.
- `fifo_bram_top.v`: módulo de topo com memória BRAM (`16 x 16 bits`), ponteiros `wr_ptr` / `rd_ptr`, contador `count` e lógica combinacional (`+1`, `-1`, manter).
