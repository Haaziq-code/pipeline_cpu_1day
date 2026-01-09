import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge

async def read_reg(dut, regnum: int) -> int:
    dut.dbg_reg_sel.value = regnum
    await RisingEdge(dut.clk)
    return int(dut.dbg_reg_data.value)

@cocotb.test()
async def test_runs_program(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    dut.rst_n.value = 0
    dut.dbg_reg_sel.value = 0
    for _ in range(10):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1

    for _ in range(500):
        await RisingEdge(dut.clk)
        if int(dut.halted.value) == 1:
            break

    assert int(dut.halted.value) == 1, "CPU did not halt!"

    r3 = await read_reg(dut, 3)   # 12
    r4 = await read_reg(dut, 4)   # 12 (loaded)
    r5 = await read_reg(dut, 5)   # 17
    r6 = await read_reg(dut, 6)   # should be 1 (flush prevents 99)

    assert r3 == 12, f"r3 wrong: {r3}"
    assert r4 == 12, f"r4 wrong: {r4}"
    assert r5 == 17, f"r5 wrong: {r5}"
    assert r6 == 1,  f"r6 wrong (branch flush failed): {r6}"

    stalls = int(dut.dbg_stall_count.value)
    flushes = int(dut.dbg_flush_count.value)

    assert stalls >= 1, f"Expected >=1 stall, got {stalls}"
    assert flushes >= 1, f"Expected >=1 flush, got {flushes}"
