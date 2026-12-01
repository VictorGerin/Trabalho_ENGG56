IVERILOG = iverilog
IVERILOG_VPI = iverilog-vpi
VVP = vvp
FLAGS = -g2012

.PHONY: all run run_entrada run_saida run_sender run_rx_entrada run_rx_saida run_receiver run_top clean

all: run

# 0. Fila VPI generica (Generator -> Driver)
SIM/vpi_queue.vpi: SIM/vpi_queue.c
	cd SIM && $(IVERILOG_VPI) vpi_queue.c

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

SIM/vpi_helper.vpi: SIM/vpi_helper.c SIM/vpi_rng.h
	cd SIM && $(IVERILOG_VPI) vpi_helper.c

SIM/sender/gen_sender.vpi: SIM/sender/gen_sender.c SIM/vpi_rng.h
	cd SIM/sender && $(IVERILOG_VPI) gen_sender.c

# Opções: make run_sender PLUSARGS="+NRAND=500 +SEED=42"
run_sender: SIM/vpi_queue.vpi SIM/vpi_helper.vpi SIM/sender/golden_sender.vpi SIM/sender/gen_sender.vpi SIM/sender/tb_sender.vvp
	$(VVP) -MSIM -mvpi_queue -mvpi_helper -MSIM/sender -mgolden_sender -mgen_sender SIM/sender/tb_sender.vvp $(PLUSARGS)

# 4. Sistema Completo (Sender + Receiver)
SIM/golden_top.vpi: SIM/golden_top.c
	cd SIM && $(IVERILOG_VPI) golden_top.c

SIM/tb_top.vvp: RTL/interfaces.sv RTL/sender/fsm_entrada_moore.sv RTL/sender/fsm_saida_moore.sv RTL/sender/sender.sv RTL/receiver/fsm_rx_entrada_moore.sv RTL/receiver/fsm_rx_saida_moore.sv RTL/receiver/receiver.sv RTL/top.sv SIM/tb_top.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_top: SIM/vpi_queue.vpi SIM/golden_top.vpi SIM/tb_top.vvp
	$(VVP) -MSIM -mvpi_queue -mgolden_top SIM/tb_top.vvp

# 5. FSM RX Entrada (Receiver)
SIM/receiver/golden_rx_entrada.vpi: SIM/receiver/golden_rx_entrada.c
	cd SIM/receiver && $(IVERILOG_VPI) golden_rx_entrada.c

SIM/receiver/tb_fsm_rx_entrada_moore.vvp: RTL/interfaces.sv RTL/receiver/fsm_rx_entrada_moore.sv SIM/receiver/tb_fsm_rx_entrada_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_rx_entrada: SIM/receiver/golden_rx_entrada.vpi SIM/receiver/tb_fsm_rx_entrada_moore.vvp
	$(VVP) -MSIM/receiver -mgolden_rx_entrada SIM/receiver/tb_fsm_rx_entrada_moore.vvp

# 6. FSM RX Saida (Receiver)
SIM/receiver/golden_rx_saida.vpi: SIM/receiver/golden_rx_saida.c
	cd SIM/receiver && $(IVERILOG_VPI) golden_rx_saida.c

SIM/receiver/tb_fsm_rx_saida_moore.vvp: RTL/interfaces.sv RTL/receiver/fsm_rx_saida_moore.sv SIM/receiver/tb_fsm_rx_saida_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_rx_saida: SIM/receiver/golden_rx_saida.vpi SIM/receiver/tb_fsm_rx_saida_moore.vvp
	$(VVP) -MSIM/receiver -mgolden_rx_saida SIM/receiver/tb_fsm_rx_saida_moore.vvp

# 7. Receiver (Top)
SIM/receiver/golden_receiver.vpi: SIM/receiver/golden_receiver.c
	cd SIM/receiver && $(IVERILOG_VPI) golden_receiver.c

SIM/receiver/tb_receiver.vvp: RTL/interfaces.sv RTL/receiver/fsm_rx_entrada_moore.sv RTL/receiver/fsm_rx_saida_moore.sv RTL/receiver/receiver.sv SIM/receiver/tb_receiver.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_receiver: SIM/vpi_queue.vpi SIM/receiver/golden_receiver.vpi SIM/receiver/tb_receiver.vvp
	$(VVP) -MSIM -mvpi_queue -MSIM/receiver -mgolden_receiver SIM/receiver/tb_receiver.vvp

run: run_entrada run_saida run_sender run_rx_entrada run_rx_saida run_receiver run_top

clean:
	rm -f SIM/*.vpi SIM/*.o SIM/*.vvp SIM/*.vcd SIM/*/*.vpi SIM/*/*.o SIM/*/*.vvp SIM/*/*.vcd
