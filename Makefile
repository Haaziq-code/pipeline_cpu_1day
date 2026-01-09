TOPLEVEL_LANG = verilog
SIM = verilator

VERILOG_SOURCES = $(PWD)/rtl/pipeline_cpu.sv
TOPLEVEL = pipeline_cpu

# Use new cocotb variable name
COCOTB_TEST_MODULES = test_pipeline_cpu

export CXX := clang++
export CXXFLAGS := -std=c++17

# Make cocotb able to import tb/test_pipeline_cpu.py
export PYTHONPATH := $(PWD)/tb:$(PYTHONPATH)

VERILATOR_ARGS += --sv --trace --trace --trace

include $(shell cocotb-config --makefiles)/Makefile.sim
