# Timing constraints for the UCIe D2D adapter (ORFS style)
current_design ucie_d2d_adapter

set clk_name      clk
set clk_port_name clk
set clk_period    2.0          ;# ns -> 500 MHz adapter clock
set clk_io_pct    0.2

set clk_port [get_ports $clk_port_name]
create_clock -name $clk_name -period $clk_period $clk_port

set non_clock_inputs [all_inputs -no_clocks]
set_input_delay  [expr $clk_period * $clk_io_pct] -clock $clk_name $non_clock_inputs
set_output_delay [expr $clk_period * $clk_io_pct] -clock $clk_name [all_outputs]
