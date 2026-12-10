#!/usr/bin/env bash
# =============================================================================
# run_regression.sh -- build once with Verilator, run every test with several
# seeds, then merge functional coverage into flow/sim/out/coverage_report.md
#
#   ./scripts/run_regression.sh                # default seeds
#   SEEDS="1 2 3 4 5" ./scripts/run_regression.sh
#   NOBUILD=1 ./scripts/run_regression.sh      # reuse existing binary
# =============================================================================
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/flow/sim/out"
SEEDS="${SEEDS:-1 2 3}"
TESTS="${TESTS:-ucie_smoke_test ucie_crc_err_test ucie_ber_test ucie_drop_test \
ucie_retrain_test ucie_lane_repair_test ucie_lane_fail_test ucie_param_mismatch_test \
ucie_pm_test ucie_sb_err_test ucie_stress_test ucie_cov_closure_test ucie_corner_test}"

if [ -z "${NOBUILD:-}" ]; then
  make -C "$ROOT/flow/sim" build || { echo "BUILD FAILED"; exit 1; }
fi
mkdir -p "$OUT/cov" "$OUT/logs"
rm -f "$OUT"/cov/*.cov

pass=0; fail=0
summary="$OUT/regression_summary.txt"
printf "%-28s %-6s %-8s %s\n" TEST SEED RESULT "SIM-TIME(us)" > "$summary"
for t in $TESTS; do
  for s in $SEEDS; do
    log="$OUT/logs/${t}_s${s}.log"
    ( cd "$OUT" && ./obj_dir/simv +UVM_TESTNAME="$t" +verilator+seed+"$s" \
        +COVFILE="cov/${t}_s${s}.cov" > "$log" 2>&1 )
    if grep -q "TEST PASSED" "$log" && ! grep -q -E "%Error|Assertion failed" "$log"; then
      res=PASS; pass=$((pass+1))
    else
      res=FAIL; fail=$((fail+1))
    fi
    t_ps=$(grep -o "@ [0-9]*: uvm_test_top \[RESULT\]" "$log" | awk '{print $2}' | tr -d ':')
    t_us=$(awk -v p="${t_ps:-0}" 'BEGIN{printf "%.1f", p/1e6}')
    printf "%-28s %-6s %-8s %s\n" "$t" "$s" "$res" "$t_us" | tee -a "$summary"
  done
done
echo "------------------------------------------------------------" | tee -a "$summary"
echo "PASSED: $pass   FAILED: $fail" | tee -a "$summary"

python3 "$ROOT/scripts/cov_merge.py" "$OUT/cov" "$OUT/coverage_report.md"
[ "$fail" -eq 0 ]
