#!/usr/bin/env bash
set -euo pipefail
echo '--- Tool versions ---'
verilator --version
openlane --version || true
echo '--- PDK environment ---'
printf 'PDK_ROOT=%s\n' "${PDK_ROOT:-<not set in this shell>}"
printf 'PDK=%s\n' "${PDK:-sky130A (OpenLane default)}"
