# 5-Stage Pipelined CPU (SystemVerilog + Verilator + cocotb)

## What this is
A 5-stage pipelined CPU (IF/ID/EX/MEM/WB) written in SystemVerilog.
Implements:
- Data forwarding (EX/MEM and MEM/WB)
- Load-use hazard detection + 1-cycle stall
- Taken-branch flush
- Simple instruction memory + data memory
- Debug counters for stall/flush events

## How to run (proof)
Requirements: verilator, python, cocotb

Run:
```bash
python3 -m venv venv
source venv/bin/activate
pip install cocotb
make

cd ~/pipeline_cpu_1day
source ~/venvs/pipelinecpu/bin/activate

perl -pi -e 's/VERILATOR_ARGS \+= --sv --trace/VERILATOR_ARGS += --sv --trace --trace-fst/g' Makefile
rm -rf sim_build results.xml
make


clear


cls
make
..
