VERILATOR ?= verilator
RTL := rtl/ucie_flit_formatter.sv
TB := tb/unit/tb_ucie_flit_formatter.sv
TOP := ucie_flit_formatter
TB_TOP := tb_ucie_flit_formatter
.PHONY: all lint sim clean openlane
all: lint sim
lint:
	$(VERILATOR) --lint-only --sv -Wall -Wno-fatal --top-module $(TOP) $(RTL)
sim:
	$(VERILATOR) --binary --timing --sv --assert -Wall -Wno-fatal --top-module $(TB_TOP) $(RTL) $(TB)
	./obj_dir/V$(TB_TOP)
openlane:
	openlane openlane/config.json
clean:
	rm -rf obj_dir openlane/runs
