IVERILOG = iverilog
IVERILOG_VPI = iverilog-vpi
VVP = vvp
FLAGS = -g2012

.PHONY: all run run_entrada run_saida run_sender run_rx_entrada run_rx_saida run_receiver run_top clean

all: run

# 0. Infraestrutura VPI compartilhada
SIM/common/vpi_queue.vpi: SIM/common/vpi_queue.c
	cd SIM/common && $(IVERILOG_VPI) vpi_queue.c

SIM/common/vpi_helper.vpi: SIM/common/vpi_helper.c SIM/common/vpi_rng.h
	cd SIM/common && $(IVERILOG_VPI) vpi_helper.c

# 1. FSM Entrada (Sender)
SIM/sender/tb_fsm_entrada/golden_entrada.vpi: SIM/sender/tb_fsm_entrada/golden_entrada.c
	cd SIM/sender/tb_fsm_entrada && $(IVERILOG_VPI) golden_entrada.c

SIM/sender/tb_fsm_entrada/gen_fsm_entrada.vpi: SIM/sender/tb_fsm_entrada/gen_fsm_entrada.c SIM/common/vpi_rng.h
	cd SIM/sender/tb_fsm_entrada && $(IVERILOG_VPI) gen_fsm_entrada.c

SIM/sender/tb_fsm_entrada/tb_fsm_entrada_moore.vvp: RTL/sender/fsm_entrada_moore.sv SIM/sender/tb_fsm_entrada/tb_fsm_entrada_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_entrada: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/sender/tb_fsm_entrada/golden_entrada.vpi SIM/sender/tb_fsm_entrada/gen_fsm_entrada.vpi SIM/sender/tb_fsm_entrada/tb_fsm_entrada_moore.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/sender/tb_fsm_entrada -mgolden_entrada -mgen_fsm_entrada SIM/sender/tb_fsm_entrada/tb_fsm_entrada_moore.vvp $(PLUSARGS)

# 2. FSM Saida (Sender)
SIM/sender/tb_fsm_saida/golden_saida.vpi: SIM/sender/tb_fsm_saida/golden_saida.c
	cd SIM/sender/tb_fsm_saida && $(IVERILOG_VPI) golden_saida.c

SIM/sender/tb_fsm_saida/gen_fsm_saida.vpi: SIM/sender/tb_fsm_saida/gen_fsm_saida.c SIM/common/vpi_rng.h
	cd SIM/sender/tb_fsm_saida && $(IVERILOG_VPI) gen_fsm_saida.c

SIM/sender/tb_fsm_saida/tb_fsm_saida_moore.vvp: RTL/sender/fsm_saida_moore.sv SIM/sender/tb_fsm_saida/tb_fsm_saida_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_saida: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/sender/tb_fsm_saida/golden_saida.vpi SIM/sender/tb_fsm_saida/gen_fsm_saida.vpi SIM/sender/tb_fsm_saida/tb_fsm_saida_moore.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/sender/tb_fsm_saida -mgolden_saida -mgen_fsm_saida SIM/sender/tb_fsm_saida/tb_fsm_saida_moore.vvp $(PLUSARGS)

# 3. Sender (Top)
SIM/sender/tb_sender/golden_sender.vpi: SIM/sender/tb_sender/golden_sender.c
	cd SIM/sender/tb_sender && $(IVERILOG_VPI) golden_sender.c

SIM/sender/tb_sender/gen_sender.vpi: SIM/sender/tb_sender/gen_sender.c SIM/common/vpi_rng.h
	cd SIM/sender/tb_sender && $(IVERILOG_VPI) gen_sender.c

SIM/sender/tb_sender/tb_sender.vvp: RTL/sender/fsm_entrada_moore.sv RTL/sender/fsm_saida_moore.sv RTL/sender/sender.sv SIM/sender/tb_sender/tb_sender.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

# Opcoes: make run_sender PLUSARGS="+NRAND=500 +SEED=42"
run_sender: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/sender/tb_sender/golden_sender.vpi SIM/sender/tb_sender/gen_sender.vpi SIM/sender/tb_sender/tb_sender.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/sender/tb_sender -mgolden_sender -mgen_sender SIM/sender/tb_sender/tb_sender.vvp $(PLUSARGS)

# 4. Sistema Completo (Sender + Receiver)
SIM/tb_top/gen_top.vpi: SIM/tb_top/gen_top.c SIM/common/vpi_rng.h
	cd SIM/tb_top && $(IVERILOG_VPI) gen_top.c

SIM/tb_top/tb_top.vvp: RTL/sender/fsm_entrada_moore.sv RTL/sender/fsm_saida_moore.sv RTL/sender/sender.sv RTL/receiver/fsm_rx_entrada_moore.sv RTL/receiver/fsm_rx_saida_moore.sv RTL/receiver/receiver.sv RTL/top.sv SIM/tb_top/tb_top.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_top: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/tb_top/gen_top.vpi SIM/tb_top/tb_top.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/tb_top -mgen_top SIM/tb_top/tb_top.vvp $(PLUSARGS)

# 5. FSM RX Entrada (Receiver)
SIM/receiver/tb_fsm_rx_entrada/golden_rx_entrada.vpi: SIM/receiver/tb_fsm_rx_entrada/golden_rx_entrada.c
	cd SIM/receiver/tb_fsm_rx_entrada && $(IVERILOG_VPI) golden_rx_entrada.c

SIM/receiver/tb_fsm_rx_entrada/gen_fsm_rx_entrada.vpi: SIM/receiver/tb_fsm_rx_entrada/gen_fsm_rx_entrada.c SIM/common/vpi_rng.h
	cd SIM/receiver/tb_fsm_rx_entrada && $(IVERILOG_VPI) gen_fsm_rx_entrada.c

SIM/receiver/tb_fsm_rx_entrada/tb_fsm_rx_entrada_moore.vvp: RTL/receiver/fsm_rx_entrada_moore.sv SIM/receiver/tb_fsm_rx_entrada/tb_fsm_rx_entrada_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_rx_entrada: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/receiver/tb_fsm_rx_entrada/golden_rx_entrada.vpi SIM/receiver/tb_fsm_rx_entrada/gen_fsm_rx_entrada.vpi SIM/receiver/tb_fsm_rx_entrada/tb_fsm_rx_entrada_moore.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/receiver/tb_fsm_rx_entrada -mgolden_rx_entrada -mgen_fsm_rx_entrada SIM/receiver/tb_fsm_rx_entrada/tb_fsm_rx_entrada_moore.vvp $(PLUSARGS)

# 6. FSM RX Saida (Receiver)
SIM/receiver/tb_fsm_rx_saida/golden_rx_saida.vpi: SIM/receiver/tb_fsm_rx_saida/golden_rx_saida.c
	cd SIM/receiver/tb_fsm_rx_saida && $(IVERILOG_VPI) golden_rx_saida.c

SIM/receiver/tb_fsm_rx_saida/gen_fsm_rx_saida.vpi: SIM/receiver/tb_fsm_rx_saida/gen_fsm_rx_saida.c SIM/common/vpi_rng.h
	cd SIM/receiver/tb_fsm_rx_saida && $(IVERILOG_VPI) gen_fsm_rx_saida.c

SIM/receiver/tb_fsm_rx_saida/tb_fsm_rx_saida_moore.vvp: RTL/receiver/fsm_rx_saida_moore.sv SIM/receiver/tb_fsm_rx_saida/tb_fsm_rx_saida_moore.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_rx_saida: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/receiver/tb_fsm_rx_saida/golden_rx_saida.vpi SIM/receiver/tb_fsm_rx_saida/gen_fsm_rx_saida.vpi SIM/receiver/tb_fsm_rx_saida/tb_fsm_rx_saida_moore.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/receiver/tb_fsm_rx_saida -mgolden_rx_saida -mgen_fsm_rx_saida SIM/receiver/tb_fsm_rx_saida/tb_fsm_rx_saida_moore.vvp $(PLUSARGS)

# 7. Receiver (Top)
SIM/receiver/tb_receiver/gen_receiver.vpi: SIM/receiver/tb_receiver/gen_receiver.c SIM/common/vpi_rng.h
	cd SIM/receiver/tb_receiver && $(IVERILOG_VPI) gen_receiver.c

SIM/receiver/tb_receiver/tb_receiver.vvp: RTL/receiver/fsm_rx_entrada_moore.sv RTL/receiver/fsm_rx_saida_moore.sv RTL/receiver/receiver.sv SIM/receiver/tb_receiver/tb_receiver.sv
	$(IVERILOG) $(FLAGS) -o $@ $^

run_receiver: SIM/common/vpi_queue.vpi SIM/common/vpi_helper.vpi SIM/receiver/tb_receiver/gen_receiver.vpi SIM/receiver/tb_receiver/tb_receiver.vvp
	$(VVP) -MSIM/common -mvpi_queue -mvpi_helper -MSIM/receiver/tb_receiver -mgen_receiver SIM/receiver/tb_receiver/tb_receiver.vvp $(PLUSARGS)

run: run_entrada run_saida run_sender run_rx_entrada run_rx_saida run_receiver run_top

clean:
	find SIM -type f \( -name "*.vpi" -o -name "*.o" -o -name "*.vvp" -o -name "*.vcd" \) -delete
