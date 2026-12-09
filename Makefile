VERILATOR ?= verilator
PYTHON ?= python3
OBJ_DIR ?= obj_dir

RTL_HEADER := rtl/ucie_flit_header_encoder.sv
RTL_CRC := rtl/ucie_crc16_gen.sv rtl/ucie_crc16_check.sv
RTL_FORMAT := rtl/ucie_flit_formatter.sv
RTL_RETRY := rtl/ucie_ack_nak_decoder.sv rtl/ucie_tx_replay_buffer.sv
RTL_TX_TOP := $(RTL_HEADER) rtl/ucie_ack_nak_decoder.sv rtl/ucie_crc16_gen.sv $(RTL_FORMAT) rtl/ucie_tx_replay_buffer.sv rtl/ucie_tx_adapter_top.sv
RTL_RX := rtl/ucie_crc16_gen.sv rtl/ucie_crc16_check.sv rtl/ucie_rx_flit_checker.sv
RTL_CONTROL := rtl/ucie_pds_controller.sv rtl/ucie_link_fsm.sv rtl/ucie_sideband_channel.sv rtl/ucie_behavioral_phy.sv rtl/ucie_lane_remap_16.sv rtl/ucie_seq_counter.sv
VFLAGS := --binary --timing --sv --assert -Wall -Wno-fatal

.PHONY: all python-test lint sim sim-flit sim-retry sim-control sim-top clean openlane uvm
all: python-test lint sim

python-test:
	PYTHONPATH=tests $(PYTHON) -m unittest discover -s tests -p 'test_*.py' -v

lint:
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_tx_adapter_top $(RTL_TX_TOP)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_rx_flit_checker $(RTL_RX)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_link_fsm $(RTL_CONTROL)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_ack_nak_decoder $(RTL_RETRY) $(RTL_HEADER)

sim: sim-flit sim-retry sim-control sim-top

sim-flit:
	mkdir -p $(OBJ_DIR)/flit
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/flit --top-module tb_flit_crc $(RTL_HEADER) $(RTL_CRC) $(RTL_FORMAT) rtl/ucie_rx_flit_checker.sv tb/unit/tb_flit_crc.sv
	$(OBJ_DIR)/flit/Vtb_flit_crc

sim-retry:
	mkdir -p $(OBJ_DIR)/retry
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/retry --top-module tb_retry_buffer $(RTL_HEADER) $(RTL_RETRY) tb/unit/tb_retry_buffer.sv
	$(OBJ_DIR)/retry/Vtb_retry_buffer

sim-control:
	mkdir -p $(OBJ_DIR)/control
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/control --top-module tb_control_phy $(RTL_CONTROL) tb/unit/tb_control_phy.sv
	$(OBJ_DIR)/control/Vtb_control_phy

sim-top:
	mkdir -p $(OBJ_DIR)/top
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/top --top-module tb_tx_adapter_top $(RTL_TX_TOP) tb/unit/tb_tx_adapter_top.sv
	$(OBJ_DIR)/top/Vtb_tx_adapter_top

openlane:
	openlane openlane/config.json

# Optional experimental UVM test. Requires a compatible Verilator release and IEEE UVM tree.
# Set UVM_HOME to the directory containing src/uvm_pkg.sv and src/uvm_macros.svh.
uvm:
	@test -n "$(UVM_HOME)" || (echo 'Set UVM_HOME to the IEEE UVM source directory' && exit 1)
	mkdir -p $(OBJ_DIR)/uvm
	$(VERILATOR) $(VFLAGS) --coverage --Mdir $(OBJ_DIR)/uvm --top-module ucie_uvm_tb \
		+incdir+$(UVM_HOME)/src +incdir+tb/uvm \
		$(UVM_HOME)/src/uvm_pkg.sv tb/uvm/ucie_flit_if.sv tb/uvm/ucie_uvm_pkg.sv \
		rtl/ucie_flit_formatter.sv tb/uvm/ucie_uvm_tb.sv
	$(OBJ_DIR)/uvm/Vucie_uvm_tb

clean:
	rm -rf $(OBJ_DIR) openlane/runs
