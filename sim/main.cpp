#include "Vpipeline_cpu.h"
#include "verilated.h"
#include "verilated_vcd_c.h"

vluint64_t main_time = 0;
double sc_time_stamp() { return main_time; }

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    auto* top = new Vpipeline_cpu;

    Verilated::traceEverOn(true);
    auto* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("sim.vcd");

    // Reset (ACTIVE-LOW): rst_n=0 resets, rst_n=1 runs
    top->clk = 0;
    top->rst_n = 0;

    for (int i = 0; i < 5; i++) {
        top->clk = 0; top->eval(); tfp->dump(main_time++);
        top->clk = 1; top->eval(); tfp->dump(main_time++);
    }

    top->rst_n = 1;

    for (int i = 0; i < 200; i++) {
        top->clk = 0; top->eval(); tfp->dump(main_time++);
        top->clk = 1; top->eval(); tfp->dump(main_time++);
        if (top->halted) break;
    }

    top->final();
    tfp->close();
    delete tfp;
    delete top;
    return 0;
}
