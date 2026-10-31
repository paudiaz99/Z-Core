#include "Vz_core_doom_axi_replay.h"
#include "verilated.h"
#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>

static double ticks = 0;
double sc_time_stamp() { return ticks; }
static std::vector<uint32_t> ram(4194304), wad, boot(64, 0x13);

static void read_hex(const char *name, std::vector<uint32_t> &data) {
    std::ifstream file(name);
    if (!file) { std::fprintf(stderr, "Cannot open %s\n", name); std::exit(1); }
    std::string word;
    size_t index = 0;
    while (file >> word) {
        if (word[0] == '@') index = std::stoul(word.substr(1), nullptr, 16);
        else {
            if (index >= data.size()) data.resize(index + 1);
            data[index++] = std::stoul(word, nullptr, 16);
        }
    }
}

static uint32_t read_memory(uint32_t address) {
    if (address < 256) return boot[address >> 2];
    if (address >= 0x12010000 && address < 0x12010000 + wad.size() * 4)
        return wad[(address - 0x12010000) >> 2];
    if (address >= 0x10000000 && address < 0x14000000)
        return ram[(address & 0xffffff) >> 2];
    return address == 0x04000008 ? 1 : 0;
}

static void write_memory(uint32_t address, uint32_t data, uint8_t strobe) {
    if (address >= 0x10000000 && address < 0x14000000) {
        auto &word = ram[(address & 0xffffff) >> 2];
        for (int j = 0; j < 4; ++j)
            if (strobe & (1 << j))
                word = (word & ~(255u << (j * 8))) | (data & (255u << (j * 8)));
    } else if (address == 0x04000000) {
        std::putchar(data & 255);
        std::fflush(stdout);
    }
}

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    const int latency = argc > 1 ? std::atoi(argv[1]) : 6;
    assert(latency > 0);
    read_hex("ram.hex", ram);
    read_hex("wad.hex", wad);
    read_hex("boot.hex", boot);
    Vz_core_doom_axi_replay dut;
    dut.rstn = dut.clk = 0;
    dut.awready = dut.wready = dut.arready = 1;
    dut.bvalid = dut.rvalid = dut.rdata = 0;
    dut.eval();
    int read_delay = 0, write_delay = 0, error_delay = 0;
    uint32_t read_address = 0, write_address = 0, write_data = 0;
    uint8_t write_strobe = 0;
    for (int cycle = 0; cycle < 50000000; ++cycle) {
        if (cycle == 3) dut.rstn = 1;
        dut.clk = 0;
        dut.eval();
        if (dut.overlap) {
            std::printf("\nFAIL: instruction/data bus ownership overlaps at cycle %d PC=%08x\n", cycle, dut.pc);
            return 2;
        }
        if (dut.trap) {
            std::printf("\nFAIL: trap cycle=%d cause=%x epc=%08x val=%08x\n",
                        cycle, dut.trap_cause, dut.trap_epc, dut.trap_val);
            return 2;
        }
        if (cycle > 3 && dut.done) {
            std::printf("\nPASS: DOOM sprite initialization through AXI (%d cycles)\n", cycle);
            dut.final();
            return 0;
        }
        if (dut.error && !error_delay) error_delay = 10000;
        if (error_delay && --error_delay == 0) {
            std::puts("FAIL: DOOM entered I_Error");
            return 1;
        }
        const bool ar = dut.arvalid && dut.arready;
        const bool aw = dut.awvalid && dut.awready;
        const bool rr = dut.rvalid && dut.rready;
        const bool br = dut.bvalid && dut.bready;
        if (ar) read_address = dut.araddr;
        if (aw) {
            assert(dut.wvalid && dut.wready);
            write_address = dut.awaddr;
            write_data = dut.wdata;
            write_strobe = dut.strb;
        }
        dut.clk = 1;
        dut.eval();
        ticks += 5;
        if (rr) { dut.rvalid = 0; dut.arready = 1; }
        if (br) { dut.bvalid = 0; dut.awready = dut.wready = 1; }
        if (read_delay && --read_delay == 0) {
            dut.rdata = read_memory(read_address);
            dut.rvalid = 1;
        }
        if (write_delay && --write_delay == 0) {
            write_memory(write_address, write_data, write_strobe);
            dut.bvalid = 1;
        }
        if (ar) { read_delay = latency; dut.arready = 0; }
        if (aw) { write_delay = latency; dut.awready = dut.wready = 0; }
        dut.clk = 0;
        dut.eval();
        ticks += 5;
        if (cycle && cycle % 1000000 == 0) {
            std::printf("\ncycles=%d PC=%08x\n", cycle, dut.pc);
            std::fflush(stdout);
        }
    }
    std::puts("FAIL: cycle limit");
    return 1;
}
