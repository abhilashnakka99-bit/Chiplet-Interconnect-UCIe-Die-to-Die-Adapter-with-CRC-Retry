#!/usr/bin/env bash
# =============================================================================
# check_env.sh -- check (and optionally install) the tools for this project
#
#   ./scripts/check_env.sh            # check only, changes nothing
#   ./scripts/check_env.sh --install  # install what is missing (asks for sudo)
#
# Written for Ubuntu 22.04 / 24.04 on WSL2.
#
# Verification needs : g++ (C++20), make, git, python3, Verilator >= 5.048
#                      (built from source: apt's Verilator is too old for UVM),
#                      z3 (solver behind randomize()), GTKWave (waveforms),
#                      the UVM library (third_party/uvm-verilator)
# Physical design    : Docker + OpenLane 2.3.10 + sky130A PDK (checked only)
# =============================================================================
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INSTALL=0; [ "${1:-}" = "--install" ] && INSTALL=1

VL_TAG="v5.050"                       # Verilator release this repo is tested with
VL_MIN="5.048"
VL_PREFIX="$HOME/tools/verilator-${VL_TAG#v}"
OL_VER="2.3.10"

ok=0; bad=0
pass() { printf "  \e[32m[ OK ]\e[0m %-14s %s\n" "$1" "$2"; ok=$((ok+1)); }
fail() { printf "  \e[31m[MISS]\e[0m %-14s %s\n" "$1" "$2"; bad=$((bad+1)); }
warn() { printf "  \e[33m[WARN]\e[0m %-14s %s\n" "$1" "$2"; }
ver_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" = "$2" ]; }   # $1 >= $2

# --------------------------------------------------------------- install
if [ $INSTALL = 1 ]; then
  echo "== Installing packages (sudo apt)"
  sudo apt-get update -qq
  sudo apt-get install -y git make autoconf g++ flex bison help2man perl \
       python3 python3-pip libfl2 libfl-dev zlib1g zlib1g-dev ccache z3 gtkwave

  [ -x "$VL_PREFIX/bin/verilator" ] && export PATH="$VL_PREFIX/bin:$PATH"
  cur=$(verilator --version 2>/dev/null | awk '{print $2}')
  if [ -z "$cur" ] || ! [[ "$cur" =~ ^[0-9]+\.[0-9]+ ]] || ! ver_ge "$cur" "$VL_MIN"; then
    echo "== Building Verilator $VL_TAG from source (10-30 min, one time)"
    mkdir -p "$HOME/tools/src" && cd "$HOME/tools/src"
    rm -rf verilator && git clone --depth 1 -b "$VL_TAG" https://github.com/verilator/verilator.git
    cd verilator && autoconf && ./configure --prefix="$VL_PREFIX" \
      && make -j"$(nproc)" && make install || { echo "Verilator build failed"; exit 1; }
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
      [ -f "$rc" ] && ! grep -q "$VL_PREFIX/bin" "$rc" && \
        echo "export PATH=\"$VL_PREFIX/bin:\$PATH\"" >> "$rc"
    done
    export PATH="$VL_PREFIX/bin:$PATH"
    cd "$ROOT"
  fi
  [ -d "$ROOT/third_party/uvm-verilator" ] || "$ROOT/scripts/setup_uvm.sh"
  echo
fi
[ -x "$VL_PREFIX/bin/verilator" ] && export PATH="$VL_PREFIX/bin:$PATH"

# --------------------------------------------------------------- check
echo "== System"
if grep -qi microsoft /proc/version 2>/dev/null; then pass "WSL" "yes"; else warn "WSL" "not WSL (fine on native Linux)"; fi
os=$(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME"); pass "OS" "${os:-unknown}"
pass "CPU / RAM" "$(nproc) cores, $(free -g | awk '/Mem/{print $2}') GiB"

echo "== Verification"
gv=$(g++ -dumpversion 2>/dev/null | cut -d. -f1)
if [ -n "$gv" ] && [ "$gv" -ge 10 ]; then pass "g++" "$(g++ -dumpversion) (C++20 OK)"; else fail "g++" "need g++ >= 10"; fi
for t in make git python3 autoconf flex bison; do
  command -v $t >/dev/null && pass "$t" "$($t --version 2>&1 | head -1 | cut -c1-50)" || fail "$t" "not found"
done
vv=$(verilator --version 2>/dev/null | awk '{print $2}')
if [ -z "$vv" ]; then fail "verilator" "not found (need >= $VL_MIN, use --install)"
elif ! [[ "$vv" =~ ^[0-9]+\.[0-9]+ ]]; then warn "verilator" "unknown version '$vv' (release $VL_TAG recommended)"
elif ver_ge "$vv" "$VL_MIN"; then pass "verilator" "$vv  ($(command -v verilator))"
else fail "verilator" "$vv is too old for UVM (need >= $VL_MIN, use --install)"; fi
command -v z3 >/dev/null && pass "z3" "$(z3 --version)" || fail "z3" "not found (randomize() needs it)"
command -v gtkwave >/dev/null && pass "gtkwave" "installed" || fail "gtkwave" "not found (waveform viewer)"
if [ -f "$ROOT/third_party/uvm-verilator/src/uvm_pkg.sv" ]; then pass "UVM library" "third_party/uvm-verilator"
else fail "UVM library" "run ./scripts/setup_uvm.sh"; fi
[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && pass "GUI (WSLg)" "display available for GTKWave" \
  || warn "GUI (WSLg)" "no display: GTKWave windows need Windows 11 WSLg"

echo "== Physical design"
if command -v docker >/dev/null && docker info >/dev/null 2>&1; then
  pass "docker" "$(docker --version | cut -d, -f1)"
  docker image inspect "ghcr.io/efabless/openlane2:$OL_VER" >/dev/null 2>&1 \
    && pass "OL2 image" "openlane2:$OL_VER" || warn "OL2 image" "pulled on first run"
else fail "docker" "not running (start Docker Desktop, WSL integration on)"; fi
olv=""
for v in "$HOME/openlane-venv" "$HOME/ASIC/openlane-env"; do
  [ -x "$v/bin/openlane" ] && olv=$("$v/bin/openlane" --version 2>/dev/null | tail -1) && olp="$v" && break
done
command -v openlane >/dev/null && olv=${olv:-$(openlane --version 2>/dev/null | tail -1)} && olp=${olp:-PATH}
[ -n "$olv" ] && pass "openlane" "$olv ($olp)" || fail "openlane" "no venv found (pip install openlane==$OL_VER)"
ls -d "${PDK_ROOT:-$HOME/.volare}"/sky130A >/dev/null 2>&1 && pass "sky130A PDK" "${PDK_ROOT:-$HOME/.volare}/sky130A" \
  || warn "sky130A PDK" "not found (OpenLane downloads it on first run)"

echo
echo "== $ok OK, $bad missing"
[ $bad -gt 0 ] && [ $INSTALL = 0 ] && echo "   Run: ./scripts/check_env.sh --install"
exit 0
