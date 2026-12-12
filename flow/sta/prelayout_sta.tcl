# =============================================================================
# prelayout_sta.tcl -- OpenROAD/OpenSTA timing of the synthesized netlist at
# the slow sky130 corner, BEFORE placement (no wire delay yet).
# Called by scripts/prelayout_timing.sh; inputs come from environment vars.
#
# Rule of thumb: keep >= 1.5 ns of slack here. Placement wires, clock skew
# and the post-route corners eat roughly that much on this die size.
# =============================================================================
read_lef     $::env(TLEF)
read_lef     $::env(CELL_LEF)
read_liberty $::env(LIB)
read_verilog $::env(NETLIST)
link_design  ucie_d2d_adapter

# same constraints as the OpenLane run, with OpenLane's sky130 defaults
foreach {k v} {CLOCK_PORT clk IO_DELAY_CONSTRAINT 20 MAX_FANOUT_CONSTRAINT 10
               MAX_TRANSITION_CONSTRAINT 1.5 OUTPUT_CAP_LOAD 33.442
               CLOCK_UNCERTAINTY_CONSTRAINT 0.25 CLOCK_TRANSITION_CONSTRAINT 0.15
               TIME_DERATING_CONSTRAINT 5 SYNTH_DRIVING_CELL sky130_fd_sc_hd__inv_2/Y
               SYNTH_CLK_DRIVING_CELL sky130_fd_sc_hd__clkbuf_4/X OPENLANE_SDC_IDEAL_CLOCKS 1} {
    if {![info exists ::env($k)]} { set ::env($k) $v }
}
source $::env(SDC)

# buffer high-fanout nets the way OpenLane does before placement
repair_design -pre_placement

set out $::env(OUT)
report_worst_slack -max
report_tns
report_checks -path_delay max -group_path_count 5 -format full_clock_expanded \
    -fields {fanout} -digits 3 > $out/prelayout_max_paths.rpt
report_checks -path_delay max -group_path_count 200 -endpoint_path_count 1 \
    -format end > $out/prelayout_endpoints.rpt
report_power > $out/prelayout_power.rpt
puts "reports written to $out"
