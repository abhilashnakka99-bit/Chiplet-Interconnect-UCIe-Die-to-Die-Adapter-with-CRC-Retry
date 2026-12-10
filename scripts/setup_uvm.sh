#!/usr/bin/env bash
# Fetch the Accellera UVM library (Verilator-friendly fork maintained by
# CHIPS Alliance) into third_party/. Only needed for Verilator runs;
# commercial simulators ship their own UVM.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/third_party"
if [ ! -d "$ROOT/third_party/uvm-verilator" ]; then
  git clone --depth 1 https://github.com/chipsalliance/uvm-verilator.git "$ROOT/third_party/uvm-verilator"
fi
echo "UVM ready: $ROOT/third_party/uvm-verilator/src"
