# =============================================================================
# ucie_d2d.sdc -- OpenLane 2 (sky130) constraints for ucie_d2d_adapter
#
# Used for BOTH place-and-route (PNR_SDC_FILE) and sign-off STA
# (SIGNOFF_SDC_FILE). It is OpenLane 2.3.10's default base.sdc with one
# addition at the end: an explicit switching activity for power analysis.
# Without it OpenSTA reports power as NaN, and that NaN crashes the
# STAPrePNR / STAMidPNR / IRDropReport steps.
#
# All numbers come from the OpenLane config variables (CLOCK_PERIOD,
# IO_DELAY_CONSTRAINT = 20 %, CLOCK_UNCERTAINTY_CONSTRAINT, ...).
# =============================================================================

set clock_port [lindex $::env(CLOCK_PORT) 0]
create_clock [get_ports $clock_port] -name $clock_port -period $::env(CLOCK_PERIOD)

# I/O budget: the other side of every pin gets 20 % of the period
set io_delay [expr $::env(CLOCK_PERIOD) * $::env(IO_DELAY_CONSTRAINT) / 100]

set_max_fanout $::env(MAX_FANOUT_CONSTRAINT) [current_design]
if { [info exists ::env(MAX_TRANSITION_CONSTRAINT)] } {
    set_max_transition $::env(MAX_TRANSITION_CONSTRAINT) [current_design]
}
if { [info exists ::env(MAX_CAPACITANCE_CONSTRAINT)] } {
    set_max_capacitance $::env(MAX_CAPACITANCE_CONSTRAINT) [current_design]
}

set clk_input [get_port $clock_port]
set clk_indx [lsearch [all_inputs] $clk_input]
set inputs_wo_clk [lreplace [all_inputs] $clk_indx $clk_indx ""]
set clocks [get_clocks $clock_port]

set_input_delay  $io_delay -clock $clocks $inputs_wo_clk
set_output_delay $io_delay -clock $clocks [all_outputs]

if { ![info exists ::env(SYNTH_CLK_DRIVING_CELL)] } {
    set ::env(SYNTH_CLK_DRIVING_CELL) $::env(SYNTH_DRIVING_CELL)
}
set_driving_cell \
    -lib_cell [lindex [split $::env(SYNTH_DRIVING_CELL) "/"] 0] \
    -pin      [lindex [split $::env(SYNTH_DRIVING_CELL) "/"] 1] $inputs_wo_clk
set_driving_cell \
    -lib_cell [lindex [split $::env(SYNTH_CLK_DRIVING_CELL) "/"] 0] \
    -pin      [lindex [split $::env(SYNTH_CLK_DRIVING_CELL) "/"] 1] $clk_input

set_load [expr $::env(OUTPUT_CAP_LOAD) / 1000.0] [all_outputs]

set_clock_uncertainty $::env(CLOCK_UNCERTAINTY_CONSTRAINT) $clocks
set_clock_transition  $::env(CLOCK_TRANSITION_CONSTRAINT)  $clocks

set_timing_derate -early [expr 1 - $::env(TIME_DERATING_CONSTRAINT) / 100.0]
set_timing_derate -late  [expr 1 + $::env(TIME_DERATING_CONSTRAINT) / 100.0]

if { [info exists ::env(OPENLANE_SDC_IDEAL_CLOCKS)] && $::env(OPENLANE_SDC_IDEAL_CLOCKS) } {
    unset_propagated_clock [all_clocks]
} else {
    set_propagated_clock [all_clocks]
}

# ---- power analysis: 10 % toggle rate on every net (fixes the NaN power)
set_power_activity -global -activity 0.1 -duty 0.5
set_power_activity -input  -activity 0.1 -duty 0.5
