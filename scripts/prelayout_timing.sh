#!/usr/bin/env bash
# =============================================================================
# prelayout_timing.sh -- one-minute timing check before a full OpenLane run.
#
#   Yosys  : synthesize rtl/ to sky130_fd_sc_hd at the slow corner
#            (ss, 100 C, 1.60 V; the corner that failed in the first run)
#   OpenSTA: time it with flow/openlane/ucie_d2d.sdc, no wires yet
#
# Run inside the OpenLane 2 container (it has yosys, openroad and $PDK_ROOT),
# from the repository root:
#     ./scripts/prelayout_timing.sh            # 10 ns clock
#     PERIOD=8 ./scripts/prelayout_timing.sh   # try another clock
# =============================================================================
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export CLOCK_PERIOD="${PERIOD:-10}"
HD="${PDK_ROOT:?set PDK_ROOT}/sky130A/libs.ref/sky130_fd_sc_hd"
export LIB="${LIB:-$HD/lib/sky130_fd_sc_hd__ss_100C_1v60.lib}"
export TLEF="${TLEF:-$HD/techlef/sky130_fd_sc_hd__nom.tlef}"
export CELL_LEF="${CELL_LEF:-$HD/lef/sky130_fd_sc_hd.lef}"
export SDC="$ROOT/flow/openlane/ucie_d2d.sdc"
export OUT="$ROOT/flow/sta/out"
export NETLIST="$OUT/ucie_d2d_adapter.ss.v"
mkdir -p "$OUT"

# same file order and read flags as OpenLane 2
RTL="ucie_pkg ucie_crc16 ucie_tx_packer ucie_rx_unpacker ucie_retry_tx ucie_retry_rx \
     ucie_sb_tx ucie_sb_rx ucie_lane_remap ucie_lane_trainer ucie_lsm ucie_d2d_adapter"
READ=""
for f in $RTL; do READ="$READ read_verilog -defer -noautowire -sv rtl/$f.sv;"; done
DU="-dont_use *probe* -dont_use *lpflow* -dont_use *clkdly* -dont_use *_0"

echo "== Yosys: synthesizing for $LIB"
yosys -q -l "$OUT/prelayout_synth.log" -p "$READ
  hierarchy -check -top ucie_d2d_adapter
  synth -flatten -top ucie_d2d_adapter
  dfflibmap -liberty $LIB $DU
  opt
  abc -liberty $LIB $DU
  hilomap -hicell sky130_fd_sc_hd__conb_1 HI -locell sky130_fd_sc_hd__conb_1 LO
  splitnets; opt_clean -purge; setundef -zero
  insbuf -buf sky130_fd_sc_hd__buf_2 A X; opt_clean
  tee -q -o $OUT/prelayout_cells.txt stat -liberty $LIB
  write_verilog -noattr -noexpr -nohex -nodec $NETLIST"
grep -E "Chip area" "$OUT/prelayout_cells.txt" || true

echo "== OpenSTA: ${CLOCK_PERIOD} ns clock, slow corner, before placement"
openroad -exit -no_init "$ROOT/flow/sta/prelayout_sta.tcl"
