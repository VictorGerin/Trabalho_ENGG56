# Posicionamento dos pinos:
# - Clocks e Reset na borda inferior
# - Interface Sender (CLK_A) na borda esquerda
# - Interface Receiver (CLK_B) na borda direita

set_io_pin_constraint -pin_names {CLK_A CLK_B RST_N} -region bottom:*
set_io_pin_constraint -pin_names {DATA_IN[*] IN_VALID IN_READY} -region left:*
set_io_pin_constraint -pin_names {DATA_OUT[*] OUT_VALID OUT_READY RX_DONE OUT_DONE} -region right:*
