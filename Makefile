IVERILOG = iverilog
IVERILOG_VPI = iverilog-vpi
VVP = vvp
FLAGS = -g2012

.PHONY: all run run_entrada run_saida run_sender clean

all: run

# 1. FSM Entrada
SIM/golden_entrada.vpi: SIM/golden_entrada.c
	cd SIM && $(IVERILOG_VPI) golden_entrada.c

SIM/tb_fsm_entrada_moore.vvp: RTL/fsm_entrada_moore.v SIM/tb_fsm_entrada_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_entrada: SIM/golden_entrada.vpi SIM/tb_fsm_entrada_moore.vvp
	$(VVP) -MSIM -mgolden_entrada SIM/tb_fsm_entrada_moore.vvp

# 2. FSM Saida
SIM/golden_saida.vpi: SIM/golden_saida.c
	cd SIM && $(IVERILOG_VPI) golden_saida.c

SIM/tb_fsm_saida_moore.vvp: RTL/fsm_saida_moore.v SIM/tb_fsm_saida_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_saida: SIM/golden_saida.vpi SIM/tb_fsm_saida_moore.vvp
	$(VVP) -MSIM -mgolden_saida SIM/tb_fsm_saida_moore.vvp

# 3. Sender (Top)
SIM/golden_sender.vpi: SIM/golden_sender.c
	cd SIM && $(IVERILOG_VPI) golden_sender.c

SIM/tb_sender.vvp: RTL/fsm_entrada_moore.v RTL/fsm_saida_moore.v RTL/sender.v SIM/tb_sender.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_sender: SIM/golden_sender.vpi SIM/tb_sender.vvp
	$(VVP) -MSIM -mgolden_sender SIM/tb_sender.vvp

run: run_entrada run_saida run_sender

clean:
	rm -f SIM/*.vpi SIM/*.o SIM/*.vvp SIM/*.vcd
