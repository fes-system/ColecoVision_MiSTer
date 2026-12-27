# ColecoVision (fes-system/ColecoVision_MiSTer, branch fes), built as mister.colecovision.
# Upstream has no constraints of its own; the fork adds one synchroniser.
#
# The SDRAM controller's reset: the PLL lock enters clk_sys through init_sync,
# whose first register is the synchroniser's (the fork's rtl/sdram.sv). The
# backslashes keep Tcl from reading [0] as a command; the name pattern gets
# the bus index as written.
set coleco_init_sync [get_registers -nowarn "${base}|emu|sdram|init_sync\[0\]"]
if {[get_collection_size $coleco_init_sync] != 1} {error "mister.colecovision SDRAM init synchroniser changed"}
set_false_path -to $coleco_init_sync
