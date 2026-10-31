# Z-Core RISC-V Processor Architecture

## Overview

Z-Core is a 32-bit RISC-V processor implementing the **RV32IM** base integer instruction set with the **Zicsr extension** for Control and Status Register access. It uses a **5-stage pipelined architecture** (IF, ID, EX, MEM, WB) with an AXI4-Lite memory interface and supports **M-mode interrupt handling**.

## Z-Core Architecture Diagram

<div align="center">
  <img src="https://github.com/user-attachments/assets/5d1e0237-2ab6-4d9c-bd10-bd1ab6458d75" alt="centered image">
  <br>
  <sup>Z-Core RV32IM Architecture Datapath Diagram.</sup>
</div>

## 1. Z-Core Processor (Control Unit) (`z_core_control_u`)

The **Control Unit** is the top-level module of the processor core. It orchestrates the operation of all internal components and manages the execution pipeline. It is responsible for:

- **Pipeline Staging**: Manages the flow of instructions through IF, ID, EX, MEM, and WB stages.
- **Control Signals**: Generates signals for register writes, memory access, and ALU operations.
- **Hazard Detection**: 
  - Detects Load-Use hazards and inserts stalls.
  - Detects Control Hazards (Branch/Jump) and flushes the pipeline.
- **Forwarding Unit**: Solves Data Hazards by forwarding results from EX/MEM and MEM/WB stages to the ID/EX stage.
- **System Signals**: Handles reset logic and halt signals (for simulation/verification).
- **Instruction Cache**: Z-Core includes a parameterizable direct-mapped instruction cache (`rtl/z_core_instr_cache.v`) used by the fetch stage to reduce repeated AXI-Lite instruction fetches on short loops and hot code paths. At a high level it stores recently fetched 32-bit instructions improving instruction throughput.
- **Data Cache**: Z-Core includes a parameterizable 2-way set-associative data cache (`rtl/z_core_data_cache.v`) with a write-back, write-allocate policy and single cycle throughput. Deploys LRU replacement policy for avoidance of potential conflicts and higher performance.
- **Branch Predictor**: A Two-Bit branch predictor is implemented. It tracks recent branches and jumps in order to predict their future behaviour. The predictor includes a Branch History Table (BHT) and a Branch Target Buffer (BTB), these are direct-mapped tables that store the predictor bits and recent branch/jump addresses.
- **CSR Access & Trap Handling**: Implements the Zicsr extension for atomic CSR read-modify-write operations and M-mode trap entry/exit logic for both **interrupts** and **exceptions**. See the [Exceptions & Interrupts Documentation](EXCEPTIONS_AND_INTERRUPTS.md) for full details.

The following components are **instantiated internally** within the Control Unit structure:

### 1.1 Instruction Decoder (`z_core_decoder`)

Decodes 32-bit RISC-V instructions into control signals and immediate values.

**Inputs:**
- `inst[31:0]` - 32-bit instruction

**Outputs:**
- `op[6:0]` - Opcode
- `rs1[4:0]`, `rs2[4:0]`, `rd[4:0]` - Register addresses
- `funct3[2:0]`, `funct7[6:0]` - Function fields
- `Iimm`, `Simm`, `Uimm`, `Bimm`, `Jimm` - Immediate values (sign-extended)

### 1.2 Register File (`z_core_reg_file`)

32 x 32-bit general-purpose registers with asynchronous read and synchronous write.

**Features:**
- Register x0 is hardwired to zero
- Two read ports (rs1, rs2)
- One write port (rd)
- Synchronous reset

**Ports:**
| Port         | Direction | Width | Description          |
|--------------|-----------|-------|----------------------|
| clk          | Input     | 1     | Clock                |
| reset        | Input     | 1     | Synchronous reset    |
| write_enable | Input     | 1     | Write enable         |
| rd           | Input     | 5     | Destination register |
| rd_in        | Input     | 32    | Data to write        |
| rs1          | Input     | 5     | Source register 1    |
| rs2          | Input     | 5     | Source register 2    |
| rs1_out      | Output    | 32    | Data from rs1        |
| rs2_out      | Output    | 32    | Data from rs2        |

### 1.3 ALU Control (`z_core_alu_ctrl`)

Generates ALU operation codes based on instruction opcode and function fields.

**ALU Operations:**
| Code | Operation | Description         |
|------|-----------|---------------------|
| 0    | ADD       | Addition            |
| 1    | SUB       | Subtraction         |
| 2    | SLL       | Shift left logical  |
| 3    | SLT       | Set less than       |
| 4    | SLTU      | Set less than (u)   |
| 5    | XOR       | Bitwise XOR         |
| 6    | SRL       | Shift right logical |
| 7    | SRA       | Shift right arith.  |
| 8    | OR        | Bitwise OR          |
| 9    | AND       | Bitwise AND         |
| 10   | BEQ       | Branch if equal     |
| 11   | BNE       | Branch if not equal |
| 12   | BLT       | Branch if less than |
| 13   | BGE       | Branch if >= (s)    |
| 14   | BLTU      | Branch if < (u)     |
| 15   | BGEU      | Branch if >= (u)    |
| 16   | MUL       | Multiplication      |
| 17   | MULH      | Multiplication high |
| 18   | MULHSU    | Multiplication high (signed) |
| 19   | MULHU     | Multiplication high (unsigned) |
| 20   | DIV       | Division                    |
| 21   | DIVU      | Division (unsigned)         |
| 22   | REM       | Remainder                   |
| 23   | REMU      | Remainder (unsigned)        |

### 1.4 ALU (`z_core_alu`)

Performs arithmetic, logical, and comparison operations. It instantiates the **Multiplication Unit** (`z_core_mult_unit`) internally.

**Ports:**
| Port          | Direction | Width | Description      |
|---------------|-----------|-------|------------------|
| alu_in1       | Input     | 32    | Operand 1        |
| alu_in2       | Input     | 32    | Operand 2        |
| alu_inst_type | Input     | 5     | Operation code   |
| alu_out       | Output    | 32    | Result           |
| alu_branch    | Output    | 1     | Branch condition |

#### 1.4.1 Multiplication Unit (`z_core_mult_unit`)

Instantiated within the ALU (`z_core_alu`), this unit performs 32×32→64 bit multiplication supporting the full **RISC-V M Extension**:

| Instruction | Operands | Description |
|-------------|----------|-------------|
| MUL | any | Lower 32 bits of product |
| MULH | signed × signed | Upper 32 bits of signed multiplication |
| MULHSU | signed × unsigned | Upper 32 bits of signed × unsigned |
| MULHU | unsigned × unsigned | Upper 32 bits of unsigned multiplication |

#### 1.4.1.1 Implementation Options

Two implementations are available, selectable via `define` in `z_core_mult_unit.v`:

| Implementation | File | Description | Use Case |
|----------------|------|-------------|----------|
| **Synth (default)** | `z_core_mult_synth.v` | Uses `*` operator | FPGA/ASIC synthesis |
| Tree | `z_core_mult_tree.v` | 62 `adder_32b` tree | Educational |

```verilog
// In z_core_mult_unit.v, line 14:
// `define USE_TREE_MULTIPLIER  // Uncomment for educational tree version
```

> [!TIP]
> The **synthesis-optimized version** is the default. It allows the synthesis tool to use DSP blocks on FPGAs or optimized multiplier cells on ASICs. The tree version is provided for educational purposes to understand the Patterson & Hennessy fast multiplication architecture in the Computer Organization and Design book.

#### 1.4.1.3 Tree Implementation Details (Educational)

The tree version follows Patterson & Hennessy Computer Organization and Design book Figure 3.7:
- 32 partial products summed in a binary tree
- 31 64-bit additions = 62 `adder_32b` instances
- O(log₂n) = 5 tree levels for 32-bit operands

**Ports:**
| Port       | Direction | Width | Description               |
|------------|-----------|-------|---------------------------|
| op1        | Input     | 32    | Multiplier                |
| op2        | Input     | 32    | Multiplicand              |
| op1_signed | Input     | 1     | Treat op1 as signed       |
| op2_signed | Input     | 1     | Treat op2 as signed       |
| result     | Output    | 64    | Product                   |

### 1.5 Division Unit (`z_core_div_unit`)

A 32÷32→32 bit divider supporting the **RISC-V M Extension** division instructions (DIV, DIVU, REM, REMU).

**Algorithm:**
Based on **Patterson & Hennessy "Computer Organization and Design" RISC-V Edition, Figure 3.8**:

```
1. Initialize: remainder = dividend, divisor in upper 32 bits
2. Repeat 33 times:
   a. remainder = remainder - divisor
   b. If result < 0: restore remainder, shift quotient left with 0
      If result ≥ 0: keep remainder, shift quotient left with 1
   c. Shift divisor right by 1
3. Apply sign correction for signed operations
```

#### 1.5.2 Performance & Pipeline Integration

| Metric | Value |
|--------|-------|
| Latency | ~68 cycles (iterative) |
| Throughput | 1/68 instructions/cycle |
| Pipelining | Non-pipelined (stalls EX stage) |

**Pipeline Handling:**
1. **Stall Generation**: When a division instruction enters the EX stage (`id_ex_is_div`):
   - `div_start` triggers the division unit.
   - `div_running` signal from the unit causes `div_stall` in the Control Unit.
   - `ex_stall` logic freezes the PC, IF/ID, and ID/EX registers.
2. **Forwarding**: The Control Unit handles data forwarding from WB and MEM stages to the division unit inputs (`alu_in1`, `alu_in2`) just like standard ALU operations.
3. **Completion**: When `div_done` asserts:
   - `div_result` is captured.
   - Stall signals are released.
   - Result proceeds to MEM and WB stages.

**Ports:**
| Port           | Direction | Width | Description               |
|----------------|-----------|-------|---------------------------|
| dividend       | Input     | 32    | Dividend                  |
| divisor        | Input     | 32    | Divisor                   |
| is_signed      | Input     | 1     | 1 = signed (DIV/REM)      |
| quotient_or_rem| Input     | 1     | 1 = quotient, 0 = remainder|
| div_start      | Input     | 1     | Start division            |
| div_running    | Output    | 1     | Division in progress      |
| div_done       | Output    | 1     | Division complete         |
| div_result     | Output    | 32    | Quotient or remainder     |

### 1.6 Load/Store Unit Logic (LSU)

Although not a standalone module, the Control Unit contains dedicated logic acting as an LSU:
- **Function**: Handles data alignment for byte/halfword/word accesses (LB, LH, LW, SB, SH, SW).
- **Alignment**:
  - Shifts write data to correct byte lanes based on address LSBs.
  - Generates appropriate Write Strobes (`wstrb`) for the AXI-Lite interface.
  - Sign-extends or zero-extends read data based on instruction type (signed vs unsigned loads).
- **Arbiter**: Manages access to the AXI-Lite Master, prioritizing data access (Load/Store) over instruction fetch if a conflict occurs.

### 1.7 AXI-Lite Master (`axil_master`)

A separate module instantiated within the Control Unit (`u_axil_master`) to handle AXI4-Lite bus protocol communication.

- **Role**: Bridges the internal simple memory interface (Request/Grant) to the AXI4-Lite protocol.
- **Channels**: Manages all 5 AXI4-Lite channels (AW, W, B, AR, R).
- **Features**:
  - Handles handshake signals (`VALID`/`READY`).
  - Serializes requests if necessary (though current CPU is single-issue blocking).
  - Converts internal read/write signals into AXI address and data phases.

### 1.8 CSR File (`z_core_csr_file`)

Implements the RISC-V **M-mode Control and Status Registers** per Privileged Spec v1.12, providing the Zicsr extension and interrupt handling infrastructure.

**Implemented CSRs:**

| Address | Name | Access | Description |
|---------|------|--------|-------------|
| `0x300` | `mstatus` | RW | Machine status (MIE, MPIE, MPP) |
| `0x301` | `misa` | RO | ISA description (hardwired RV32IM) |
| `0x304` | `mie` | RW | Interrupt enable bits (MEIE, MTIE, MSIE) |
| `0x305` | `mtvec` | RW | Trap vector base address |
| `0x340` | `mscratch` | RW | Scratch register for trap handlers |
| `0x341` | `mepc` | RW | Exception program counter |
| `0x342` | `mcause` | RW | Trap cause (interrupt bit + code) |
| `0x343` | `mtval` | RW | Trap value |
| `0x344` | `mip` | RO | Interrupt pending (driven by external inputs) |
| `0xB00` | `mcycle` | RO | Cycle counter (low 32 bits) |
| `0xB80` | `mcycleh` | RO | Cycle counter (high 32 bits) |
| `0xB02` | `minstret` | RO | Retired instruction counter (low 32 bits) |
| `0xB82` | `minstreth` | RO | Retired instruction counter (high 32 bits) |

**Key Features:**
- Atomic read-modify-write for all CSR instructions (CSRRW/S/C and immediate variants)
- Trap entry: saves `mepc`, `mcause`, sets `MPIE←MIE`, `MIE←0`
- MRET: restores `MIE←MPIE`, `MPIE←1`, returns to `mepc`
- Interrupt pending output gated by `mstatus.MIE & mie & mip`

> For complete register bit fields, interrupt priority, pipeline integration details, and usage examples, see the [Exceptions & Interrupts Documentation](EXCEPTIONS_AND_INTERRUPTS.md).


## 2. Peripherals & Interconnect

These components reside **outside** the Z-Core Control Unit and are connected via the AXI-Lite bus.

### 2.1 AXI-Lite RAM (`axil_ram`)

The **AXI-Lite RAM** serves as the main memory for the SoC, storing both program instructions and data. It is an AXI4-Lite slave module designed for high compatibility and simple integration.

### 2.2 AXI-Lite Interconnect (`axil_interconnect`)

Connects the Control Unit (Master) to multiple Slaves based on the address map.

**Configuration:**
- 1 Slave Interface (from Control Unit)
- 4 Master Interfaces (to Memory, UART, GPIO, Timer)

### 2.3 UART (`axil_uart`)
- Base Address: `0x0400_0000`
- Size: 4KB
- Uses direct AXI-Lite Slave interface logic.

### 2.4 GPIO (`axil_gpio`)
- Base Address: `0x0400_1000`
- Size: 4KB
- Uses direct AXI-Lite Slave interface logic.

### 2.5 Timer (`axil_timer`)
- Base Address: `0x0400_2000`
- Size: 4KB
- Uses direct AXI-Lite Slave interface logic.


## Supported Instructions

The Z-Core implements the **RV32IM** Instruction Set Architecture with the **Zicsr** extension, supporting the following instructions.

### R-Type (Register-Register)
```
ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND, MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM, REMU
```

### I-Type (Immediate)
```
ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
LB, LH, LW, LBU, LHU (Load instructions)
JALR
```

### S-Type (Store)
```
SB, SH, SW
```

### B-Type (Branch)
```
BEQ, BNE, BLT, BGE, BLTU, BGEU
```

### U-Type (Upper Immediate)
```
LUI, AUIPC
```

### J-Type (Jump)
```
JAL
```

### System (Zicsr Extension)
```
CSRRW, CSRRS, CSRRC, CSRRWI, CSRRSI, CSRRCI
MRET, ECALL, EBREAK
```

## Memory Map

The processor uses a unified address space for instructions and data:

| Address Range             | Device        | Description           |
|---------------------------|---------------|-----------------------|
| `0x0000_0000` - `0x03FF_FFFF` | Memory (RAM)  | Program & Data (64MB) |
| `0x0400_0000` - `0x0400_0FFF` | UART          | Serial Communication  |
| `0x0400_1000` - `0x0400_1FFF` | GPIO          | General Purpose I/O   |
| `0x0400_2000` - `0x0400_2FFF` | Timer         | 64-bit Timer/Counter    |


### Data-cache miss counter

`mhpmcounter12`/`mhpmcounter12h` (`0xb0c`/`0xb8c`) count cached demand
load/store misses, once per MEM request, including write-buffer-forwarded
misses. Cache hits, uncached MMIO, refills and maintenance are excluded.
Read-only aliases are `hpmcounter12`/`hpmcounter12h` (`0xc0c`/`0xc8c`).

The read-only Machine bank at `0xfc0 + index` / `0xfe0 + index` holds independent
User-mode counts for indices 0 and 2–12. The M-only baseline has zero User counts;
the Linux preparation adds M/U privilege qualification. Total counters retain
their existing meanings. Run `python3 tb/run-dcache-counter.py` for demand-miss,
64-bit rollover and alias checks. Linux exposes `perf stat -e dcache-misses -u`.
