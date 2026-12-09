#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' '--- Tool versions ---'
verilator --version
openlane --version || true

printf '%s\n' '--- PDK environment ---'
printf 'PDK_ROOT=%s\n' "${PDK_ROOT:-<not set in this shell>}"
printf 'PDK=%s\n' "${PDK:-sky130A (OpenLane default)}"
