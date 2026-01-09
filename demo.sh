#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

echo "== Pipeline CPU Demo =="
echo "Repo: $(pwd)"
echo "Verilator: $(verilator --version 2>/dev/null || echo 'not installed')"

# Python env
if [ ! -d .venv ]; then
  echo "ERROR: .venv not found. Run: python3 -m venv .venv && source .venv/bin/activate && pip install cocotb"
  exit 1
fi
source .venv/bin/activate

echo
echo "== Tooling =="
echo "python: $(python --version)"
echo "cocotb-config: $(cocotb-config --version)"

echo
echo "== Clean + run test program =="
rm -rf sim_build results.xml
# Example: pass your program hex; adjust if your Makefile uses a different var name
make sim IMEM=programs/branch.hex

echo
echo "== Outputs =="
[ -f results.xml ] && echo "JUnit results: results.xml"
[ -f sim.vcd ] && echo "Waveform: sim.vcd"
echo
echo "PASS: Simulation completed."
