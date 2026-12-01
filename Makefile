IVERILOG = iverilog
IVERILOG_VPI = iverilog-vpi
VVP = vvp
FLAGS = -g2012

.PHONY: all run run_entrada run_saida run_sender run_top clean

all: run

# 1. FSM Entrada (Sender)
SIM/sender/golden_entrada.vpi: SIM/sender/golden_entrada.c
	cd SIM/sender && $(IVERILOG_VPI) golden_entrada.c

SIM/sender/tb_fsm_entrada_moore.vvp: RTL/interfaces.sv RTL/sender/fsm_entrada_moore.sv SIM/sender/tb_fsm_entrada_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_entrada: SIM/sender/golden_entrada.vpi SIM/sender/tb_fsm_entrada_moore.vvp
	$(VVP) -MSIM/sender -mgolden_entrada SIM/sender/tb_fsm_entrada_moore.vvp

# 2. FSM Saida (Sender)
SIM/sender/golden_saida.vpi: SIM/sender/golden_saida.c
	cd SIM/sender && $(IVERILOG_VPI) golden_saida.c

SIM/sender/tb_fsm_saida_moore.vvp: RTL/interfaces.sv RTL/sender/fsm_saida_moore.sv SIM/sender/tb_fsm_saida_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_saida: SIM/sender/golden_saida.vpi SIM/sender/tb_fsm_saida_moore.vvp
	$(VVP) -MSIM/sender -mgolden_saida SIM/sender/tb_fsm_saida_moore.vvp

# 3. Sender (Top)
SIM/sender/golden_sender.vpi: SIM/sender/golden_sender.c
	cd SIM/sender && $(IVERILOG_VPI) golden_sender.c

SIM/sender/tb_sender.vvp: RTL/interfaces.sv RTL/sender/fsm_entrada_moore.sv RTL/sender/fsm_saida_moore.sv RTL/sender/sender.sv SIM/sender/tb_sender.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_sender: SIM/sender/golden_sender.vpi SIM/sender/tb_sender.vvp
	$(VVP) -MSIM/sender -mgolden_sender SIM/sender/tb_sender.vvp

# 4. Sistema Completo (Sender + Receiver)
SIM/golden_top.vpi: SIM/golden_top.c
	cd SIM && $(IVERILOG_VPI) golden_top.c

SIM/tb_top.vvp: RTL/interfaces.sv RTL/sender/fsm_entrada_moore.sv RTL/sender/fsm_saida_moore.sv RTL/sender/sender.sv RTL/receiver/fsm_rx_entrada_moore.sv RTL/receiver/fsm_rx_saida_moore.sv RTL/receiver/receiver.sv SIM/tb_top.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_top: SIM/golden_top.vpi SIM/tb_top.vvp
	$(VVP) -MSIM -mgolden_top SIM/tb_top.vvp

run: run_entrada run_saida run_sender run_top

clean:
	rm -f SIM/*.vpi SIM/*.o SIM/*.vvp SIM/*.vcd SIM/*/*.vpi SIM/*/*.o SIM/*/*.vvp SIM/*/*.vcd
