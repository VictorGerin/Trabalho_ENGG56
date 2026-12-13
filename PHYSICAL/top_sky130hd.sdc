# Restricoes temporais CDC - Trabalho ENGG56 (top) - Plataforma: sky130hd
# Dois dominios de clock assincronos: CLK_A (Sender, 100 MHz) e CLK_B (Receiver, 62.5 MHz)

create_clock -name CLK_A -period 10.0 [get_ports CLK_A]
create_clock -name CLK_B -period 16.0 [get_ports CLK_B]

# Clocks assincronos: STA nao tenta fechar timing entre dominios distintos
set_clock_groups -asynchronous -group [get_clocks CLK_A] -group [get_clocks CLK_B]
set_false_path -from [get_clocks CLK_A] -to [get_clocks CLK_B]
set_false_path -from [get_clocks CLK_B] -to [get_clocks CLK_A]

# Reset global com assertion assincrona
set_false_path -from [get_ports RST_N]

# Atrasos de entrada/saida - dominio CLK_A (Sender)
set_input_delay  2.0 -clock CLK_A [get_ports {DATA_IN[*] IN_VALID}]
set_output_delay 2.0 -clock CLK_A [get_ports {IN_READY}]

# Atrasos de entrada/saida - dominio CLK_B (Receiver)
set_input_delay  2.0 -clock CLK_B [get_ports {OUT_READY}]
set_output_delay 2.0 -clock CLK_B [get_ports {DATA_OUT[*] OUT_VALID RX_DONE OUT_DONE}]

# Input drive: porta NOT mais fraca da biblioteca sky130hd (sky130_fd_sc_hd__inv_1, pino Y)
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_1 -pin Y [get_ports {DATA_IN[*] IN_VALID OUT_READY RST_N}]

# Output load: maior capacitancia de entrada da biblioteca sky130hd (sky130_fd_sc_hd__lpflow_clkinvkapwr_16/A = 0.0383 pF = 38.3 fF)
set_load [get_property [get_lib_pins sky130_fd_sc_hd__tt_025C_1v80/sky130_fd_sc_hd__lpflow_clkinvkapwr_16/A] capacitance] [all_outputs]
