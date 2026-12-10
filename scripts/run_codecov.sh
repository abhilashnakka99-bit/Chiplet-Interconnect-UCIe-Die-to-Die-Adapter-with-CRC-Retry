#!/usr/bin/env bash
# Build a coverage-instrumented Verilator model, run every test (seed 1) and
# summarise RTL line/branch/toggle coverage into flow/sim/out_cov/codecov_report.md
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/flow/sim/out_cov"
make -C "$ROOT/flow/sim" build CODECOV=1 OUT="$OUT"
mkdir -p "$OUT/cov" "$OUT/logs" "$OUT/codecov"
rm -f "$OUT"/codecov/*.dat
TESTS="${TESTS:-ucie_smoke_test ucie_crc_err_test ucie_ber_test ucie_drop_test ucie_retrain_test \
ucie_lane_repair_test ucie_lane_fail_test ucie_param_mismatch_test ucie_pm_test ucie_sb_err_test \
ucie_stress_test ucie_cov_closure_test ucie_corner_test}"
cd "$OUT"
for t in $TESTS; do
  ./obj_dir/simv +UVM_TESTNAME="$t" +verilator+seed+1 +COVFILE="cov/$t.cov" \
      +verilator+coverage+file+"codecov/$t.dat" > "logs/$t.log" 2>&1 || true
  grep -q "TEST PASSED" "logs/$t.log" && echo "PASS $t" || echo "FAIL $t"
done
python3 "$ROOT/scripts/codecov_report.py" "$OUT/codecov_report.md" "$OUT"/codecov/*.dat
