IVERILOG = iverilog
IVERILOG_VPI = iverilog-vpi
VVP = vvp
FLAGS = -g2012

.PHONY: all run run_entrada run_saida run_sender clean

all: run

# 1. FSM Entrada (Sender)
SIM/sender/golden_entrada.vpi: SIM/sender/golden_entrada.c
	cd SIM/sender && $(IVERILOG_VPI) golden_entrada.c

SIM/sender/tb_fsm_entrada_moore.vvp: RTL/sender/fsm_entrada_moore.v SIM/sender/tb_fsm_entrada_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_entrada: SIM/sender/golden_entrada.vpi SIM/sender/tb_fsm_entrada_moore.vvp
	$(VVP) -MSIM/sender -mgolden_entrada SIM/sender/tb_fsm_entrada_moore.vvp

# 2. FSM Saida (Sender)
SIM/sender/golden_saida.vpi: SIM/sender/golden_saida.c
	cd SIM/sender && $(IVERILOG_VPI) golden_saida.c

SIM/sender/tb_fsm_saida_moore.vvp: RTL/sender/fsm_saida_moore.v SIM/sender/tb_fsm_saida_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_saida: SIM/sender/golden_saida.vpi SIM/sender/tb_fsm_saida_moore.vvp
	$(VVP) -MSIM/sender -mgolden_saida SIM/sender/tb_fsm_saida_moore.vvp

# 3. Sender (Top)
SIM/sender/golden_sender.vpi: SIM/sender/golden_sender.c
	cd SIM/sender && $(IVERILOG_VPI) golden_sender.c

SIM/sender/tb_sender.vvp: RTL/sender/fsm_entrada_moore.v RTL/sender/fsm_saida_moore.v RTL/sender/sender.v SIM/sender/tb_sender.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_sender: SIM/sender/golden_sender.vpi SIM/sender/tb_sender.vvp
	$(VVP) -MSIM/sender -mgolden_sender SIM/sender/tb_sender.vvp

run: run_entrada run_saida run_sender

clean:
	rm -f SIM/*.vpi SIM/*.o SIM/*.vvp SIM/*.vcd SIM/*/*.vpi SIM/*/*.o SIM/*/*.vvp SIM/*/*.vcd
