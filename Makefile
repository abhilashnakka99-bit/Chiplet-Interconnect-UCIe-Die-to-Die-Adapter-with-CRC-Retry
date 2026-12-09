VERILATOR ?= verilator
PYTHON ?= python3
OBJ_DIR ?= obj_dir

RTL_HEADER := rtl/ucie_flit_header_encoder.sv
RTL_CRC := rtl/ucie_crc16_gen.sv rtl/ucie_crc16_check.sv
RTL_FORMAT := rtl/ucie_flit_formatter.sv
RTL_RETRY := rtl/ucie_ack_nak_decoder.sv rtl/ucie_tx_replay_buffer.sv rtl/ucie_retry_timeout_ctrl.sv
RTL_TX_TOP := $(RTL_HEADER) rtl/ucie_ack_nak_decoder.sv rtl/ucie_retry_timeout_ctrl.sv rtl/ucie_crc16_gen.sv $(RTL_FORMAT) rtl/ucie_tx_replay_buffer.sv rtl/ucie_tx_adapter_top.sv
RTL_RX := rtl/ucie_crc16_gen.sv rtl/ucie_crc16_check.sv rtl/ucie_rx_flit_checker.sv
RTL_CONTROL := rtl/ucie_pds_controller.sv rtl/ucie_pds_stream_tx.sv rtl/ucie_rdi_stream_rx.sv rtl/ucie_link_fsm.sv rtl/ucie_fdi_rdi_state_bridge.sv rtl/ucie_sideband_channel.sv rtl/ucie_sideband_opcode_decode.sv rtl/ucie_sideband_packet_codec.sv rtl/ucie_sideband_credit_ctrl.sv rtl/ucie_sideband_packet_tx.sv rtl/ucie_sideband_packet_rx.sv rtl/ucie_behavioral_phy.sv rtl/ucie_lane_remap_16.sv rtl/ucie_seq_counter.sv
RTL_ADAPTER := rtl/ucie_seq_counter.sv $(RTL_TX_TOP) rtl/ucie_pds_stream_tx.sv rtl/ucie_rdi_stream_rx.sv rtl/ucie_fdi_rdi_state_bridge.sv rtl/ucie_crc16_check.sv rtl/ucie_rx_flit_checker.sv rtl/ucie_fdi_rdi_adapter.sv
RTL_SIDEBAND := rtl/ucie_sideband_opcode_decode.sv rtl/ucie_sideband_packet_codec.sv rtl/ucie_sideband_credit_ctrl.sv rtl/ucie_sideband_packet_tx.sv rtl/ucie_sideband_packet_rx.sv
VFLAGS := --binary --timing --sv --assert -Wall -Wno-fatal

.PHONY: all python-test lint sim sim-flit sim-retry sim-control sim-top sim-pds sim-timeout sim-sideband sim-fdi-rdi clean openlane uvm
all: python-test lint sim

python-test:
	PYTHONPATH=tests $(PYTHON) -m unittest discover -s tests -p 'test_*.py' -v

lint:
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_tx_adapter_top $(RTL_TX_TOP)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_rx_flit_checker $(RTL_RX)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_fdi_rdi_adapter $(RTL_ADAPTER)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_sideband_packet_tx $(RTL_SIDEBAND)
	$(VERILATOR) --lint-only --sv --assert -Wall -Wno-fatal --top-module ucie_lane_remap_16 rtl/ucie_lane_remap_16.sv

sim: sim-flit sim-retry sim-control sim-top sim-pds sim-timeout sim-sideband sim-fdi-rdi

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

sim-pds:
	mkdir -p $(OBJ_DIR)/pds
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/pds --top-module tb_pds_stream_tx rtl/ucie_pds_stream_tx.sv tb/unit/tb_pds_stream_tx.sv
	$(OBJ_DIR)/pds/Vtb_pds_stream_tx

sim-timeout:
	mkdir -p $(OBJ_DIR)/timeout
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/timeout --top-module tb_retry_timeout_ctrl rtl/ucie_retry_timeout_ctrl.sv rtl/ucie_seq_counter.sv tb/unit/tb_retry_timeout_ctrl.sv
	$(OBJ_DIR)/timeout/Vtb_retry_timeout_ctrl

sim-sideband:
	mkdir -p $(OBJ_DIR)/sideband
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/sideband --top-module tb_sideband_packet $(RTL_SIDEBAND) tb/unit/tb_sideband_packet.sv
	$(OBJ_DIR)/sideband/Vtb_sideband_packet

sim-fdi-rdi:
	mkdir -p $(OBJ_DIR)/fdi_rdi
	$(VERILATOR) $(VFLAGS) --Mdir $(OBJ_DIR)/fdi_rdi --top-module tb_fdi_rdi_adapter $(RTL_ADAPTER) tb/unit/tb_fdi_rdi_adapter.sv
	$(OBJ_DIR)/fdi_rdi/Vtb_fdi_rdi_adapter

# The class-based UVM testbench requires a simulator with IEEE 1800.2
# UVM support. Verilator's lightweight class support is not used as a substitute.
UVM_SIM ?= questa
UVM_HOME ?=

uvm:
	@test -n "$(UVM_HOME)" || (echo 'Set UVM_HOME to the IEEE 1800.2 UVM source directory' && exit 1)
ifeq ($(UVM_SIM),questa)
	vlib work
	vlog -sv -timescale 1ns/1ps +incdir+$(UVM_HOME)/src +incdir+tb/uvm \
		$(UVM_HOME)/src/uvm_pkg.sv tb/uvm/ucie_flit_if.sv tb/uvm/ucie_uvm_pkg.sv \
		$(RTL_ADAPTER) $(RTL_SIDEBAND) tb/uvm/ucie_uvm_tb.sv
	vsim -c ucie_uvm_tb -do "run -all; quit -f"
else ifeq ($(UVM_SIM),xcelium)
	xrun -64bit -sv -uvm -uvmhome $(UVM_HOME) -timescale 1ns/1ps \
		-incdir $(UVM_HOME)/src -incdir tb/uvm \
		tb/uvm/ucie_flit_if.sv $(UVM_HOME)/src/uvm_pkg.sv tb/uvm/ucie_uvm_pkg.sv \
		$(RTL_ADAPTER) $(RTL_SIDEBAND) tb/uvm/ucie_uvm_tb.sv -top ucie_uvm_tb -R
else
	@echo "Unsupported UVM_SIM=$(UVM_SIM); use questa or xcelium" && exit 1
endif

openlane:
	openlane openlane/config.json

clean:
	rm -rf $(OBJ_DIR) openlane/runs work transcript vsim.wlf
