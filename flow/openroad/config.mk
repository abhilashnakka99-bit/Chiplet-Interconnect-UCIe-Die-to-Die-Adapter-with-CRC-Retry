# =============================================================================
# OpenROAD-flow-scripts (ORFS) design config for the UCIe D2D adapter
#
# Setup (once):
#   git clone https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts
#   mkdir -p OpenROAD-flow-scripts/flow/designs/nangate45/ucie_d2d
#   mkdir -p OpenROAD-flow-scripts/flow/designs/src/ucie_d2d
#   cp <this repo>/rtl/*.sv                  OpenROAD-flow-scripts/flow/designs/src/ucie_d2d/
#   cp <this repo>/flow/openroad/config.mk   OpenROAD-flow-scripts/flow/designs/nangate45/ucie_d2d/
#   cp <this repo>/constraints/ucie_d2d.sdc  OpenROAD-flow-scripts/flow/designs/nangate45/ucie_d2d/
# Run:
#   cd OpenROAD-flow-scripts/flow
#   make DESIGN_CONFIG=./designs/nangate45/ucie_d2d/config.mk
# Results: flow/reports/nangate45/ucie_d2d/base/  (area, timing, power)
#          flow/results/nangate45/ucie_d2d/base/6_final.gds
# =============================================================================
export DESIGN_NICKNAME = ucie_d2d
export DESIGN_NAME     = ucie_d2d_adapter
export PLATFORM        = nangate45

# Order matters: the package must be read first.
SRC = $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)
export VERILOG_FILES = $(SRC)/ucie_pkg.sv \
                       $(SRC)/ucie_crc16.sv \
                       $(SRC)/ucie_tx_packer.sv \
                       $(SRC)/ucie_rx_unpacker.sv \
                       $(SRC)/ucie_retry_tx.sv \
                       $(SRC)/ucie_retry_rx.sv \
                       $(SRC)/ucie_sb_tx.sv \
                       $(SRC)/ucie_sb_rx.sv \
                       $(SRC)/ucie_lane_remap.sv \
                       $(SRC)/ucie_lane_trainer.sv \
                       $(SRC)/ucie_lsm.sv \
                       $(SRC)/ucie_d2d_adapter.sv

export SDC_FILE = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NICKNAME)/ucie_d2d.sdc

# ~1850 I/O pins (2 x 256-bit FDI + 2 x 612-bit mainband) need a large
# perimeter, so the die is pad/pin-limited rather than logic-limited.
export DIE_AREA   = 0 0 1400 1400
export CORE_AREA  = 20 20 1380 1380
export PLACE_DENSITY = 0.55

# Uncomment if global routing congests around the pin-dense edges
# export PLACE_PINS_ARGS = -min_distance 2
