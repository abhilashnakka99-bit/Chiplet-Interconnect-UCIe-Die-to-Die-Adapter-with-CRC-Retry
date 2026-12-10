# =============================================================================
# UCIe D2D adapter -- simulation Makefile
#   ./scripts/setup_uvm.sh                  (once) fetch UVM for Verilator
#   make -C flow/sim build                  compile with Verilator (free)
#   make -C flow/sim run TEST=ucie_smoke_test SEED=1
#   make -C flow/sim regress                run all tests, merge coverage
#   make -C flow/sim questa TEST=...        Siemens Questa
#   make -C flow/sim vcs    TEST=...        Synopsys VCS
#   make -C flow/sim xcelium TEST=...       Cadence Xcelium
# Run from the repository root:  make -C flow/sim <target>
# =============================================================================
ROOT     ?= $(abspath ../..)
UVM_HOME ?= $(ROOT)/third_party/uvm-verilator/src
TEST     ?= ucie_smoke_test
SEED     ?= 1
FILES    := -f rtl/rtl.f -f tb/tb.f          # relative to ROOT (we cd there)
OUT      ?= $(ROOT)/flow/sim/out

VERILATOR ?= verilator
VFLAGS = --binary --timing --assert -j 2 \
         -Wno-fatal -Wno-lint -Wno-style -Wno-COVERIGN -Wno-IMPORTSTAR -Wno-TIMESCALEMOD \
         +define+UVM_NO_DPI +incdir+$(UVM_HOME) $(UVM_HOME)/uvm_pkg.sv \
         --top-module tb_top -CFLAGS -O1 -Mdir $(OUT)/obj_dir -o simv
ifeq ($(CODECOV),1)
VFLAGS += --coverage-line --coverage-toggle --coverage-user
endif

.PHONY: build run regress clean questa vcs xcelium

build:
	mkdir -p $(OUT)
	cd $(ROOT) && $(VERILATOR) $(VFLAGS) $(FILES)

run:
	mkdir -p $(OUT)/cov $(OUT)/logs
	cd $(OUT) && ./obj_dir/simv +UVM_TESTNAME=$(TEST) +verilator+seed+$(SEED) \
	   +COVFILE=cov/$(TEST)_s$(SEED).cov $(PLUSARGS) 2>&1 | tee logs/$(TEST)_s$(SEED).log

regress:
	cd $(ROOT) && ./scripts/run_regression.sh

clean:
	rm -rf $(OUT)

# ---------------------------------------------------------------- commercial
QUESTA_UVM ?= $(QUESTA_HOME)/verilog_src/uvm-1.2/src
questa:
	cd $(ROOT) && vlib work && \
	vlog -sv -mfcu -timescale 1ns/1ps +cover=bcesft +incdir+$(QUESTA_UVM) $(FILES) && \
	vsim -c tb_top -coverage -L mtiUvm +UVM_TESTNAME=$(TEST) -sv_seed $(SEED) \
	     -do "coverage save -onexit $(TEST).ucdb; run -all; quit -f"

vcs:
	cd $(ROOT) && vcs -sverilog -full64 -ntb_opts uvm-1.2 -timescale=1ns/1ps \
	     -cm line+cond+fsm+tgl+assert $(FILES) -o simv && \
	./simv +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED) -cm line+cond+fsm+tgl+assert

xcelium:
	cd $(ROOT) && xrun -sv -uvm -access +r -coverage all $(FILES) \
	     +UVM_TESTNAME=$(TEST) -svseed $(SEED)
