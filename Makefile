RTL_SRCS = RTL/fsm_entrada_moore.v
TB_SRCS  = SIM/tb_fsm_entrada_moore.sv
VPI_SRC  = SIM/golden_model.c
VPI_BIN  = SIM/golden_model.vpi
SIM_BIN  = SIM/sim.vvp
VCD_FILE = SIM/tb_fsm_entrada_moore.vcd

.PHONY: all vpi sim run clean

all: run

vpi: $(VPI_BIN)

$(VPI_BIN): $(VPI_SRC)
	iverilog-vpi --name=golden_model $(VPI_SRC)
	mv golden_model.vpi $(VPI_BIN)
	rm -f golden_model.o

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	iverilog -g2012 -o $(SIM_BIN) $(RTL_SRCS) $(TB_SRCS)

sim: $(SIM_BIN)

run: $(VPI_BIN) $(SIM_BIN)
	vvp -MSIM -mgolden_model $(SIM_BIN)

clean:
	rm -f $(VPI_BIN) $(SIM_BIN) $(VCD_FILE) golden_model.o
