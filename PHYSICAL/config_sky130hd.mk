# Configuracao ORFS - sky130hd
export PLATFORM    = sky130hd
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

export SDC_FILE       = $(PROJECT_DIR)/PHYSICAL/top_sky130hd.sdc
export IO_CONSTRAINTS = $(PROJECT_DIR)/PHYSICAL/io_constraints.tcl

# Dimensionamento automatico com utilizacao de 80% e margem de 10 um
export CORE_UTILIZATION = 85
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN = 3

# Otimizacao de area na sintese logica (ABC)
export ABC_AREA = 1
