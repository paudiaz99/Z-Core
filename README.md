<div align="center">
<pre>
███████╗       ██████╗ ██████╗ ██████╗ ███████╗
╚══███╔╝      ██╔════╝██╔═══██╗██╔══██╗██╔════╝
  ███╔╝ █████╗██║     ██║   ██║██████╔╝█████╗  
 ███╔╝  ╚════╝██║     ██║   ██║██╔══██╗██╔══╝  
███████╗      ╚██████╗╚██████╔╝██║  ██║███████╗
╚══════╝       ╚═════╝ ╚═════╝ ╚═╝  ╚═╝╚══════╝
</pre>
</div>

<div align="center">

**A lightweight RISC-V RV32IMACZicsr processor**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Verilog](https://img.shields.io/badge/HDL-Verilog-blue.svg)](https://en.wikipedia.org/wiki/Verilog)
![RISC-V](https://img.shields.io/badge/RISC--V-RV32IMACZicsr-green?logo=riscv)
[![Compliance](https://img.shields.io/badge/RISCOF-RV32IMAC%20145%20pass-brightgreen.svg)](https://github.com/riscv-software-src/riscof)

</div>

---

## Features

- **5-Stage Pipeline** - Classic RISC-V 5-stage pipeline implementation
- **RV32IMAC+Zicsr Implementation** - Integer, multiply/divide, atomic, compressed, and CSR instructions
- **M-Mode Trap Handling** - Exceptions (ECALL, EBREAK, Illegal) and Interrupts (Timer, External, Software)

- **Non-blocking memory path** - By having a non-blocking memory path, we can overlap requests and improve bandwidth. This mostly benefits videogames that rely on memory bandwidth and access latency.
- **Modular Design** - Clean separation of concerns with individual modules
- **Comprehensive Testbenches** - Automated testing for all components
- **Well Documented** - Extensive documentation and code comments
- **Educational Focus** - Perfect for learning computer architecture

## Block Diagram

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="doc/images/z-core-soc-dark.svg">
    <img src="doc/images/z-core-soc-light.svg" alt="Z-Core SoC block diagram">
  </picture>
  <br>
  <sup>Z-Core SoC Architecture.</sup>
</div>

## Z-Core RV32IM Architecture
<div align="center">
  <img src="https://github.com/user-attachments/assets/5d1e0237-2ab6-4d9c-bd10-bd1ab6458d75" alt="centered image">
  <br>
  <sup>Z-Core RV32IM Architecture Datapath Diagram.</sup>
</div>

> [!WARNING]
> This datapath diagram is outdated. It shows an earlier RV32IM version of the core and does not reflect the current RV32IMAC microarchitecture.

> [!NOTE]
> For a more detailed description of the Z-Core architecture, see the **[Z-Core Architecture Document](doc/Z_CORE_ARCHITECTURE.md)**, or the following website, where I dive into the details of the processor: https://paudiazcuesta.com/work/z-core/.

## Supported Instructions

| Type | Instructions | Description |
|------|-------------|-------------|
| **R-Type** | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND`, `MUL`, `MULH`, `MULHSU`, `MULHU`, `DIV`, `DIVU`, `REM`, `REMU` | Register-register operations |
| **I-Type** | `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI` | Immediate operations |
| **Load** | `LB`, `LH`, `LW`, `LBU`, `LHU` | Memory load |
| **Store** | `SB`, `SH`, `SW` | Memory store |
| **Branch** | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU` | Conditional branching |
| **Jump** | `JAL`, `JALR` | Jump and link |
| **Upper** | `LUI`, `AUIPC` | Upper immediate |
| **Zicsr** | `CSRRW`, `CSRRS`, `CSRRC`, `CSRRWI`, `CSRRSI`, `CSRRCI` | CSR read-modify-write |
| **Atomic** | `LR.W`, `SC.W`, `AMOSWAP.W`, `AMOADD.W`, `AMOAND.W`, `AMOOR.W`, `AMOXOR.W`, `AMOMAX.W`, `AMOMAXU.W`, `AMOMIN.W`, `AMOMINU.W` | A extension |
| **Compressed** | RV32C | 16-bit forms of the instructions above |
| **System** | `FENCE`, `FENCE.I`, `MRET`, `ECALL`, `EBREAK` | Memory order, instruction fence, trap return, environment call, breakpoint |

## Project Structure

```text
Z-Core/
├── rtl/
│   ├── z_core_top_model.v       # SoC top
│   ├── z_core_control_u.v       # Pipeline
│   ├── z_core_decoder.v
│   ├── z_core_decompressor.v    # C extension
│   ├── z_core_fetch_buffer.v
│   ├── z_core_reg_file.v
│   ├── z_core_alu.v
│   ├── z_core_alu_ctrl.v
│   ├── z_core_mult_unit.v
│   ├── z_core_mult_tree.v
│   ├── z_core_mult_synth.v
│   ├── z_core_div_unit.v
│   ├── z_core_branch_pred.v     # Predictor and return stack
│   ├── z_core_instr_cache.v
│   ├── z_core_iprefetch.v
│   ├── z_core_data_cache.v
│   ├── z_core_write_buffer.v
│   ├── z_core_mshr.v
│   ├── z_core_scoreboard.v
│   ├── z_core_csr_file.v
│   ├── z_core_pma.v
│   ├── z_core_pma_map.vh
│   ├── axil_master.v            # AXI4 subset master
│   ├── axil_interconnect.v
│   ├── axi_mem.v
│   ├── axil_uart.v
│   ├── axil_gpio.v
│   ├── axil_timer.v
│   ├── z_core_32b_timer.v
│   ├── arbiter.v
│   ├── priority_encoder.v
│   └── flist.vc
├── tb/
│   ├── Makefile                 # Compile, run and regressions
│   ├── questa/                  # Questa waveform scripts
│   ├── z_core_control_u_tb.sv   # Main core bench
│   ├── z_core_alu_tb.v
│   ├── z_core_alu_ctrl_tb.v
│   ├── z_core_decoder_tb.v
│   ├── z_core_reg_file_tb.v
│   ├── tb_mult_unit.v
│   ├── z_core_div_unit_tb.v
│   ├── z_core_compressed_tb.sv
│   ├── z_core_decompressor_tb.sv
│   ├── z_core_branch_pred_tb.sv
│   ├── z_core_ras_tb.sv
│   ├── z_core_trap_tb.sv
│   ├── z_core_counter_tb.sv
│   ├── z_core_instr_cache_tb.sv
│   ├── z_core_data_cache_tb.sv
│   ├── z_core_fetch_buffer_tb.sv
│   ├── z_core_iprefetch_tb.sv
│   ├── z_core_mshr_tb.sv
│   ├── z_core_geometry_tb.sv
│   ├── z_core_memstress_tb.sv
│   ├── z_core_write_buffer_tb.sv
│   ├── axi_burst_tb.sv
│   ├── axil_gpio_tb.v
│   ├── axil_timer_tb.sv
│   └── z_core_riscof_tb.sv
├── doc/
│   ├── Z_CORE_ARCHITECTURE.md
│   ├── PIPELINE.md
│   ├── CACHE.md
│   ├── AXI_INTERFACE.md
│   ├── VERIFICATION.md
│   ├── EXCEPTIONS_AND_INTERRUPTS.md
│   ├── UART.md
│   ├── GPIO.md
│   └── TIMER.md
└── LICENSE
```

## Quick Start

### Prerequisites

- [QuestaSim FPGA Edition](https://www.altera.com/downloads/simulation-tools/questa-fpgas-pro-edition-software-version-25-3) (questa) or [Altair DSim](https://learn.altair.com/courses/getting-started-with-dsim-elearning) (dsim) or [Icarus Verilog](https://steveicarus.github.io/iverilog/) (iverilog) for simulation
- [GTKWave](http://gtkwave.sourceforge.net/) or [Surfer](https://gitlab.com/surfer-project/surfer) for waveform viewing (optional)
- [Slang - System Verilog Language Services](https://github.com/MikePopoloski/slang) for linting (optional)

### Installation

```bash
# Clone the repository
git clone https://github.com/paudiaz99/Z-Core.git
cd Z-Core

# Create simulation directory
mkdir -p sim
```

### Running Tests
- assumes Questa FPGA Edition, Altair DSim or Icarus Verilog is installed and contained in user's PATH environment variable 

```bash
# Run full system batch-mode test using Questa Sim (default)
cd sim
make -f ../tb/Makefile run

# Run full system batch-mode test using Icarus Verilog
cd sim
make -f ../tb/Makefile run SIM=iverilog

# Run full system debug test using Questa Sim
cd sim
make -f ../tb/Makefile run debug=1

# Run full system batch-mode test using Altair Dsim
cd sim
make -f ../tb/Makefile run SIM=dsim

# Run full system debug test using Altair Dsim
cd sim
make -f ../tb/Makefile run SIM=dsim debug=1

# Run every self-contained testbench in parallel using Icarus Verilog
cd sim
make -j4 -f ../tb/Makefile all SIM=iverilog
```

### Compressed ISA regression

From `sim/`, run `make -f ../tb/Makefile regression-rvc SIM=iverilog`. The main control bench below includes the compressed cases. RISCOF on RV32IMAC is 145 passed and 37 failed; those 37 are the same unsupported PMP tests and alignment tests that assume no C extension.

### Expected Output

```
  ___________________________________________________________
 |           Z-Core RISC-V Processor Test Suite              |
 |              RV32IMAC+Zicsr Instruction Set               |
 |___________________________________________________________|
 
 --- Loading Test 1: Arithmetic Operations ---
 
 === Test 1 Results: Arithmetic ===
   [PASS] ADDI x2, x0, 10: x2 = 10 (10 signed)
   [PASS] ADDI x3, x0, 7: x3 = 7 (7 signed)
  ...

 ___________________________________________________________
|                    TEST SUMMARY                           |
|___________________________________________________________|
|  Total Tests: 1320                                         |
|  Passed:      1320                                         |
|  Failed:        0                                         |
|___________________________________________________________|
|         ALL TESTS PASSED SUCCESSFULLY                     |
|  Test Duration: 4390926 ns                                |
|  Clock Cycles:  439092                                    |
|  Instructions:  166446                                     |
|  I$ Hits:       166022                                     |
|  D$ Hits:       500                                       |
|  Writes=        243, Reads=        170                    |
|___________________________________________________________|

```

### Viewing Waveforms

```bash
# With GTK Wave
gtkwave sim/z_core_control_u_tb.vcd

# With Surfer
surfer sim/z_core_control_u_tb.vcd
```

## Test Coverage

The processor has been verified with a comprehensive system-level testbench (`tb/z_core_control_u_tb.sv`) plus dedicated module/unit testbenches.

| Test Suite | Description |
|------------|-------------|
| Arithmetic | ADD, SUB, ADDI |
| Logical | AND, OR, XOR, ANDI, ORI, XORI |
| Shifts | SLL, SRL, SRA, SLLI, SRLI, SRAI |
| Memory | LW, SW with AXI transactions |
| Compare | SLT, SLTU, SLTI, SLTIU |
| Upper Immediate | LUI, AUIPC |
| Integration | Fibonacci sequence |
| Branches | BEQ, BNE, BLT, BGE, BLTU, BGEU |
| Jumps | JAL, JALR, JALR+offset |
| Loop | Backward branch (sum 0..4) |
| IO Access | UART STATUS register |
| GPIO | Bidirectional GPIO |
| Byte/Halfword | LB, LH, LBU, LHU, SB, SH |
| UART Loopback | TX→RX data verification |
| M Extension | MUL, DIV, REM, Forwarding Stress |
| Stress Tests | RAW hazards, ALU coverage, Nested Loops, Mem Patterns |
| I-Cache Stress | Locality loops and two-way conflict misses |
| D-Cache Stress | Write-back persistence, Way conflicts, Hit storms |
| Timer | Timer overflow and underflow |
| External Counter Timer | External counter timer mode |
| CSR Read/Write (Zicsr) | CSRRW, CSRRS, CSRRC, CSRRWI, CSRRSI, CSRRCI |
| Exceptions | ECALL, EBREAK, Illegal instruction traps |
| Timer Interrupt | Timer compare-match interrupt with MRET return |
| IRQ + Branch Pred Loop | Timer IRQ during actively predicted branch loop |
| Exception at Branch Target | Synchronous exception at mispredicted branch target |
| MRET Into Branch | MRET return into branch with predictor state |
| **RISCOF Compliance** | **RV32IMAC architectural tests: 145 passed, 37 failed (unsupported PMP, and alignment tests that expect no C extension)** |


## Performance

| Metric | Value |
|--------|-------|
| Pipeline Stages | 5-Stage (IF, ID, EX, MEM, WB) |
| Throughput | ~1 cycle per instruction (ideal, depends on instruction locality) |
| Register File | 32 x 32-bit |
| Memory Interface | AXI4 subset with IDs: INCR bursts of 1 or 4 beats, up to 4 queued line reads, posted line writes (peripherals AXI4-Lite) |
| Memory Size | 64KB (configurable) |
| I-Cache | 32 KiB, 2-way, 16-byte lines filled by one burst, next-line prefetch |
| D-Cache | 32 KiB, 2-way, 16-byte lines, write-back / write-allocate, LRU |
| Write Buffer | 8 entries, one 16-byte line each, drained as one 4-beat burst |
| MSHR | 4 line entries × 4 load slots; store misses overlapped; I-side queued reads; register scoreboard |

## Performance Monitoring

Z-Core includes a basic hardware performance-monitoring facility. The **mcycle** CSR counts the number of clock cycles executed by the processor core on which the hart is running. The **minstret** CSR counts the number of instructions the hart has retired. Additionally, Z-Core has performance counters **mhpmcounter3–mhpmcounter11**, and memory-system counters **mhpmcounter13–mhpmcounter31** (see [CACHE.md](doc/CACHE.md)). For a deep performance analysis of the Z-Core, you can visit the following post on my website: https://paudiazcuesta.com/posts/z-core-performance/. I dive into the performance of the Z-Core design using DOOM, STREAM and CoreMark/MHz as main benchmarks.

| Counter Name | Event |
|--------------|-------|
| mcycle | Clock Cycles |
| minstret | Retired Instructions |
| mhpmcounter3 | Instruction Cache Hits |
| mhpmcounter4 | Data Cache Hits |
| mhpmcounter5 | Load Requests (every load, cache hit or miss, cached or uncached) |
| mhpmcounter6 | Store Requests (every store, cache hit or miss, cached or uncached) |
| mhpmcounter7 | Branch Mispredictions |
| mhpmcounter8 | Pipeline flushes |
| mhpmcounter9 | Instruction Cache Misses (retired instruction consumed in the cycle its demanded word arrived from memory; later words of the same line streaming in count as hits) |
| mhpmcounter10 | Memory Instruction Fetches (one per demand I-side bus transaction; prefetches are not counted) |
| mhpmcounter11 | Uncached Data Accesses |
| mhpmcounter12 | Data Cache Misses |

Data cache rates are derived from these counters. Every load and store contributes exactly
one event to `mhpmcounter5` or `mhpmcounter6`, and `mhpmcounter4` counts hits for loads and
stores alike, so:

```
cacheable accesses = mhpmcounter5 + mhpmcounter6 - mhpmcounter11
D$ hit rate        = mhpmcounter4 / cacheable accesses
D$ miss rate       = 1 - D$ hit rate
```

> [!NOTE]
> For additional information regarding performance monitoring, refer to the RISC-V Privileged Specification Version 1.12.


## Configuration

The processor is parameterizable through top-level parameters:

```verilog
module z_core_top #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 32,
    parameter MEM_ADDR_WIDTH = 16,      // 64KB memory
    parameter INST_CACHE_DEPTH = 4096,  // words per I-cache way
    parameter DATA_CACHE_DEPTH = 4096,  // words per D-cache way
    parameter N_GPIO = 64,
    parameter PIPELINE_OUTPUT = 0
)(
    input wire clk,
    input wire rstn
);
```

## Documentation

Detailed documentation is available in the `doc/` directory:

- **[Architecture](doc/Z_CORE_ARCHITECTURE.md)** - Detailed architecture overview
- **[AXI Interface](doc/AXI_INTERFACE.md)** - AXI4 subset used for memory, AXI4-Lite peripherals
- **[Pipeline](doc/PIPELINE.md)** - Pipeline implementation details
- **[Cache](doc/CACHE.md)** - Caches, prefetch, write buffer and MSHR
- **[GPIO](doc/GPIO.md)** - Bidirectional GPIO module
- **[UART](doc/UART.md)** - Serial UART module
- **[Timer](doc/TIMER.md)** - Serial Timer module
- **[Exceptions & Interrupts](doc/EXCEPTIONS_AND_INTERRUPTS.md)** - M-mode trap handling details
- **[Verification](doc/VERIFICATION.md)** - Test coverage and verification methodology

## Roadmap

- [x] RV32I base integer instructions
- [x] AXI4-Lite memory interface
- [x] Comprehensive testbench
- [x] Modular IO (UART, GPIO)
- [x] Pipelining for improved throughput
- [x] FPGA synthesis and validation **[Z-Core-FPGA repository](https://github.com/paudiaz99/Z-Core-FPGA)** 
- [x] M extension (multiply/divide)
- [x] Instruction cache (2-way, 16-byte lines, burst fill, next-line prefetch)
- [x] **Timer**
- [x] **Branch prediction**
- [x] **Interrupt support**
- [x] **CSR Unit & Zicsr extension (CSR instructions)**
- [x] **Exception / Trap Handling (Illegal Inst, ECALL, EBREAK)**
- [x] **Data Cache**
- [x] **Hybrid GShare branch predictor (Similar to Tournament)**
- [x] **Write Buffer**
- [x] **RISC-V A extension (atomic instructions)**
- [x] **RISC-V C extension (compressed instructions; testbench verified)**
- [x] **Boot Linux on Z-Core**
- [x] Return Address Stack
- [x] Write coalescing in the write buffer
- [x] **AXI4 bus subset (INCR line bursts for cache fills and write-backs)**
- [x] Non-blocking data cache (line-merged MSHR, overlapped store misses, I-side queued reads)
- [ ] Simple stride prefetcher
- [ ] RISC-V V extension (vector instructions)
- [ ] Dual Issue superscalar
- [ ] Tightly coupled MMU for AI acceleration
- [ ] RISC-V F extension (single-precision floating-point instructions)
- [ ] RISC-V D extension (double-precision floating-point instructions)

## Contributing

Contributions are welcome. Please feel free to submit a Pull Request.

### Possible Contributions

- Any feature in the roadmap.
- More of the AXI4 protocol beyond the current line-burst subset.
- Extensive verification of corner cases and error handling. UVM Verification is welcomed.
- Any cool feature you can think of!:D

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [RISC-V Foundation](https://riscv.org/) for the open ISA specification
- [Alex Forencich](https://github.com/alexforencich) for the AXI-Lite RAM module
- The open-source hardware community

## About the Project

The aim of this project is to gain a practical understanding of Computer Architecture and SoC design by building a system-on-chip. The implementation blends custom RTL, written from scratch, with established open-source modules (such as the AXI-Lite infrastructure) and utilizes AI tools to assist in development and verification. This project demonstrates the ability to architect a system, integrate third-party IP, and adopt modern engineering workflows.

---

<div align="center">

**Built for learning computer architecture and SoC design :D**

</div>
