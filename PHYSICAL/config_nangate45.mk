# Configuracao ORFS - nangate45
export PLATFORM    = nangate45
export DESIGN_NAME = top

PROJECT_DIR = /home/asic/ENGG56/Trabalho_ENGG56

export VERILOG_FILES = \
    $(PROJECT_DIR)/RTL/sender/fsm_entrada_moore.sv \
    $(PROJECT_DIR)/RTL/sender/fsm_saida_moore.sv \
    $(PROJECT_DIR)/RTL/sender/sender.sv \
    $(PROJECT_DIR)/RTL/receiver/fsm_rx_entrada_moore.sv \
    $(PROJECT_DIR)/RTL/receiver/fsm_rx_saida_moore.sv \
    $(PROJECT_DIR)/RTL/receiver/receiver.sv \
    $(PROJECT_DIR)/RTL/top.sv

export SDC_FILE       = $(PROJECT_DIR)/PHYSICAL/top_nangate45.sdc
export IO_CONSTRAINTS = $(PROJECT_DIR)/PHYSICAL/io_constraints.tcl

# Dimensionamento automatico com utilizacao de 80% e margem de 10 um
export CORE_UTILIZATION = 88
export PLACE_DENSITY = 0.95
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN = 2

