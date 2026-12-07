# CA2 — Single-Cycle RISC-V Processor

**Computer Architecture · SystemVerilog · RV32I subset · 32-bit datapath**


A single-cycle RISC-V processor designed from modular SystemVerilog components, a small two-pass Python assembler, and a self-checking testbench. It implements the **16 instructions required by CA2**, rather than the full RV32I ISA. The datapath is structural and the control unit is combinational.

The sorting program has been compiled and executed on the actual RTL model using Icarus Verilog: **20 signed integers sorted correctly, 1,609 cycles to the terminal loop, zero mismatches**. Independent exhaustive instruction testing and hardware synthesis have not been completed.

## Contents

- [1. Project layout and execution](#1-project-layout-and-execution)
- [2. Processor architecture](#2-processor-architecture)
- [3. Configuration and data types](#3-configuration-and-data-types)
- [4. Instruction formats and immediate reconstruction](#4-instruction-formats-and-immediate-reconstruction)
- [5. RTL modules and internal logic](#5-rtl-modules-and-internal-logic)
- [6. Control signals and instruction encodings](#6-control-signals-and-instruction-encodings)
- [7. Individual instruction datapaths](#7-individual-instruction-datapaths)
- [8. Assembler](#8-assembler)
- [9. Sorting program](#9-sorting-program)
- [10. Testbench and verified results](#10-testbench-and-verified-results)
- [11. Limits and design decisions](#11-limits-and-design-decisions)

## 1. Project layout and execution

```text
CA2/
├── assembler/
│   ├── assembly_to_machine.py
│   └── sort.s
├── src/
│   ├── RISCV_CONFIG.sv
│   ├── RISCV.sv
│   ├── DATAPATH.sv
│   ├── CONTROLLER.sv        # module CONTROL
│   ├── INSTDEC.sv
│   ├── INSTMEM.sv
│   ├── DATAMEM.sv
│   ├── RF.sv
│   ├── ALU.sv
│   ├── ADDER.sv
│   ├── COUNTER.sv
│   └── MUX.sv
├── Testbench.sv
├── Makefile
├── inst.mem                # generated instruction image
├── data.mem                # initial signed data words
├── sim/                    # generated simulation output
└── report/
```

The layout follows the most recent project tree and successful terminal run. The controller's filename is `CONTROLLER.sv`, but its module name is `CONTROL`. The earlier standalone `IMMEXT` is no longer instantiated; immediate reconstruction is part of `INSTDEC`.

### Run from the project root

```bash
make clean
make assemble
make compile
make simulate
```

`make assemble` invokes `python3 assembler/assembly_to_machine.py assembler/sort.s inst.mem`. The Makefile compiles `RISCV_CONFIG.sv` first, then the remaining RTL and `Testbench.sv`, using `iverilog -g2012 -Wall -s Testbench`. `vvp sim/RISCV.vvp` runs the simulation. Both memory images must be in the simulator's working directory.

```mermaid
flowchart LR
    A["sort.s"] --> B["Python assembler"] --> C["inst.mem"]
    D["data.mem"] --> E["RTL simulation"]
    C --> E
    F["SystemVerilog sources"] --> G["Icarus compiler"] --> E
    H["Testbench"] --> E --> I["Before / After / Expected / PASS"]
```

## 2. Processor architecture

| Property | Implementation |
|---|---|
| Architecture | Single-cycle, Harvard-style separate instruction and data arrays |
| Integer data and PC width | 32 bits |
| Base instruction width | 32 bits |
| Register file | 32 registers, two combinational read ports, one rising-edge write port |
| Instruction / data memories | 8,192 × 32-bit words each; 32 KiB each |
| Memory addressing | Byte addresses, word index `adr[31:2]` |
| ALU | ADD, SUB, AND, OR, XOR, signed SLT |
| Reset | Active high; PC and RF reset to zero, memories reload hex files |
| Control | 12-bit packed control bundle |
| Decoded instruction | 72-bit packed field bundle |

### 2.1 Top-level hierarchy

```mermaid
flowchart TB
    TB["Testbench"] -->|"clk, rst"| TOP["RISCV"]
    TOP --> DP["DATAPATH"]
    TOP --> CU["CONTROL"]
    DP -->|"decoded_instr_t · 72 bits"| CU
    CU -->|"control_t · 12 bits"| DP
    DP --> PC["COUNTER × 1"]
    DP --> AD["ADDER × 2"]
    DP --> IM["INSTMEM × 1"]
    DP --> ID["INSTDEC × 1"]
    DP --> RF["RF × 1"]
    DP --> ALU["ALU × 1"]
    DP --> DM["DATAMEM × 1"]
    DP --> MX["MUX × 6"]
    DP --> BL["Branch decision and JALR mask"]
```

### 2.2 Complete structural datapath

Solid arrows carry data or addresses; dashed arrows represent control or branch-condition signals. The three write-back MUX instances are shown individually, just as in `DATAPATH.sv`. All wide data paths are 32-bit unless otherwise labeled.

```mermaid
flowchart LR
    PC["Program_Counter<br/>PC"] --> IM["Instruction_Memory"] --> ID["Instruction_Decoder"]
    ID -->|"rs1, rs2, rd · 5 bits each"| RF["Register_File"]
    ID -->|"opc, f3, f7 and decoded bundle"| CU["CONTROL"]
    ID --> IMM["decoded.imm"]
    PC --> P4["PC_Adder<br/>PC + 4"]
    PC --> PT["Branch_Adder<br/>PC + imm"]
    IMM --> PT
    RF -->|"Read_Data1"| ALU["ALU_Unit"]
    RF -->|"Read_Data2"| MB["ALU_B_MUX"]
    IMM --> MB -->|"ALU_B"| ALU
    RF -->|"Read_Data2 / store data"| DM["Data_Memory"]
    ALU -->|"Alu_result / adr"| DM
    ALU --> W0["WB_MUX0"]
    DM -->|"Memory_Data"| W0
    P4 --> W1["WB_MUX1"]
    IMM --> W1
    W0 --> W2["WB_MUX2"]
    W1 --> W2
    W2 -->|"Write_Back"| RF
    ALU -.->|"Zero_flag"| BD["Branch decision"]
    CU -.->|"branch, branch_ne, jump"| BD
    P4 --> BM["Branch_MUX"]
    PT --> BM
    BD -.->|"Take_Target"| BM
    ALU --> MASK["Clear bit 0"] --> JM["JALR_MUX"]
    BM --> JM -->|"Next_PC"| PC
    CU -.->|"jalr"| JM
    CU -.->|"alu_src_b"| MB
    CU -.->|"alu_func"| ALU
    CU -.->|"mem_write"| DM
    CU -.->|"reg_write"| RF
    CU -.->|"wb_sel bit 0"| W0
    CU -.->|"wb_sel bit 0"| W1
    CU -.->|"wb_sel bit 1"| W2
    classDef state fill:#dceef8,stroke:#246b94,color:#142c40;
    classDef comb fill:#e0f3ed,stroke:#087e83,color:#153c39;
    class PC,RF,DM,IM state;
    class ID,ALU,CU,MB,PT,P4,BD,MASK,BM,JM,W0,W1,W2 comb;
```

### 2.3 One instruction per cycle

Fetch, decode, execute, memory access and write-back are **logical phases**, not five pipeline stages. Between rising edges, combinational logic settles. On the next rising edge, the PC advances and enabled register or memory writes occur. There are no pipeline registers, forwarding paths or stalls.

```mermaid
flowchart LR
    E0["Rising edge k<br/>PC and state available"] --> F["Fetch"] --> D["Decode / register read"] --> X["ALU / branch"] --> M["Memory read"] --> W["Select write-back"] --> E1["Rising edge k+1<br/>Commit PC / RF / memory"]
```

## 3. Configuration and data types

`RISCV_CONFIG.sv` is a SystemVerilog package, not a module or class. It declares compile-time constants and types; it does not allocate registers or gates by itself. There are no object-oriented classes in this project; the actual abstractions are packed structs, a packed union, enums, typedefs, RTL modules and Python functions.

### 3.1 Parameters

| Name | Value / expression | Purpose |
|---|---:|---|
| `XLEN` | 32 | Integer register and data width |
| `INSTRUCTION_WIDTH` | 32 | Fixed instruction width |
| `ADDR_WIDTH`, `PC_WIDTH` | `XLEN` | Byte address and PC width |
| `DATAMEM_DEPTH`, `INSTMEM_DEPTH` | 8192 | Number of word entries |
| `REGFILE_DEPTH` | 32 | Architectural registers |
| `REGISTER_ADDRESS_WIDTH` | `$clog2(REGFILE_DEPTH)` = 5 | Register index width |
| `SHAMT_WIDTH` | `$clog2(XLEN)` = 5 | Extracted shift field (unused by this subset) |
| `OPCODE_WIDTH`, `FUNCT7_WIDTH` | 7 | Instruction field widths |
| `FUNCT3_WIDTH`, `ALUFUNC_WIDTH` | 3 | Function field and internal ALU selection widths |
| `BYTE_WIDTH` | 8 | Bits per byte |

```mermaid
flowchart TD
    X["XLEN = 32"] --> A["ADDR_WIDTH / PC_WIDTH"] --> AT["addr_t / pc_t"]
    X --> DT["data_t · signed 32"]
    X --> SH["SHAMT_WIDTH = 5"] --> ST["shamt_t"]
    RW["REGFILE_DEPTH = 32"] --> RA["REGISTER_ADDRESS_WIDTH = 5"] --> RT["reg_addr_t"]
    IW["INSTRUCTION_WIDTH = 32"] --> IT["instr_t"]
    FW["Opcode / funct field widths"] --> FT["opcode_t / func3_t / func7_t"]
    AW["ALUFUNC_WIDTH = 3"] --> AF["alufunc_t"]
```

### 3.2 Basic typedefs

| Type | Packed representation | Meaning |
|---|---|---|
| `data_t` | `logic signed [31:0]` | Integer data, signed by declaration |
| `addr_t` | `logic [31:0]` | Byte address |
| `pc_t` | `logic [31:0]` | Program counter |
| `instr_t` | `logic [31:0]` | Raw instruction |
| `reg_addr_t` | `logic [4:0]` | Register index |
| `opcode_t` | `logic [6:0]` | Opcode bits |
| `func3_t` | `logic [2:0]` | funct3 bits |
| `func7_t` | `logic [6:0]` | funct7 bits |
| `shamt_t` | `logic [4:0]` | Shift amount field; unused by current ALU |

### 3.3 Enumerations

The ALU codes and write-back codes are **internal implementation choices**, unlike the ISA opcode and funct fields.

```mermaid
flowchart LR
    A["alufunc_t · 3 bits"] --> A0["000 ADD"] & A1["001 SUB"] & A2["010 AND"] & A3["011 OR"] & A4["100 XOR"] & A5["101 SLT"]
    W["wb_sel_t · 2 bits"] --> W0["00 WB_ALU"] & W1["01 WB_MEM"] & W2["10 WB_PC4"] & W3["11 WB_IMM"]
```

| `instr_format_t` (3 bits) | Value | Recognized opcode groups (hex) |
|---|---:|---|
| R_TYPE | 0 | OP (33) |
| I_TYPE | 1 | OP_IMM (13), LOAD (03), JALR (67), MISC_MEM (0F), SYSTEM (73) |
| S_TYPE | 2 | STORE (23) |
| B_TYPE | 3 | BRANCH (63) |
| U_TYPE | 4 | LUI (37), AUIPC (17) |
| J_TYPE | 5 | JAL (6F) |
| INVALID_TYPE | 6 | Unrecognized opcode group |

```mermaid
flowchart LR
    O["opcode_enum_t · 7 bits"] --> R["OP 0x33"] --> RT["R_TYPE · 0"]
    O --> I["OP_IMM / LOAD / JALR<br/>MISC_MEM / SYSTEM"] --> IT["I_TYPE · 1"]
    O --> S["STORE 0x23"] --> ST["S_TYPE · 2"]
    O --> B["BRANCH 0x63"] --> BT["B_TYPE · 3"]
    O --> U["LUI / AUIPC"] --> UT["U_TYPE · 4"]
    O --> J["JAL 0x6F"] --> JT["J_TYPE · 5"]
    O --> X["Other bit patterns"] --> XT["INVALID_TYPE · 6"]
```

`AUIPC`, `MISC_MEM`, and `SYSTEM` have opcode constants and limited format recognition, but **are not executable instructions in this processor**. The format enum is assigned implicitly in declaration order; `INVALID_TYPE` is 6, not 7.

### 3.4 Packed instruction union

Each format struct occupies exactly 32 bits. `common_instr_t` contains `payload[24:0]` and `opc[6:0]`. `instruction_t` overlays all views on the same bits; no storage or MUX is created just by the declaration.

```mermaid
flowchart TD
    U["instruction_t<br/>union packed · 32 shared bits"] --> R["raw : instr_t"]
    U --> C["common : common_instr_t<br/>payload 25 + opc 7"]
    U --> RT["R : rtype_t"] & IT["I : itype_t"] & ST["S : stype_t"]
    U --> BT["B : btype_t"] & UT["U : utype_t"] & JT["J : jtype_t"]
```

### 3.5 Decoded instruction bundle — `decoded_instr_t`

Unlike the union, this `struct packed` holds separate fields at distinct bit positions. The bit layout below follows declaration order (MSB first).

| Packed bits | Field | Width |
|---|---|---:|
| 71:65 | `opc` | 7 |
| 64:60 | `rs1` | 5 |
| 59:55 | `rs2` | 5 |
| 54:50 | `rd` | 5 |
| 49:47 | `f3` | 3 |
| 46:40 | `f7` | 7 |
| 39:8 | `imm` | 32 |
| 7:3 | `shamt` | 5 |
| 2:0 | `format` | 3 |

Total: **72 bits**. Unused fields may contain instruction bits that have no architectural meaning for that instruction; the controller disables their side effects.

```mermaid
flowchart LR
    I["32-bit instruction"] --> D["INSTDEC"]
    D --> O["opc 7 / f3 3 / f7 7"] --> C["CONTROL"]
    D --> R["rs1 5 / rs2 5 / rd 5"] --> RF["RF"]
    D --> M["imm 32"] --> DP["Datapath"]
    D --> S["shamt 5 / format 3<br/>metadata"]
```

### 3.6 Control bundle — `control_t`

| Packed bits | Field | Meaning |
|---|---|---|
| 11 | `reg_write` | Enable register write |
| 10 | `mem_write` | Enable data memory write |
| 9 | `alu_src_b` | 0: register, 1: immediate |
| 8:6 | `alu_func` | Internal ALU operation |
| 5 | `branch` | Conditional branch enable |
| 4 | `branch_ne` | 0: equality, 1: inequality |
| 3 | `jump` | Unconditional target selection |
| 2 | `jalr` | Override PC with masked ALU result |
| 1:0 | `wb_sel` | Write-back source |

Total: **12 bits**. There is no `alu_src_a` or `mem_read` field; ALU A always comes from RF and data memory read is combinational.

```mermaid
flowchart LR
    C["control_t · 12 bits"] --> R["reg_write"] --> RF["RF"]
    C --> M["mem_write"] --> DM["DATAMEM"]
    C --> A["alu_src_b / alu_func"] --> ALU["Operand MUX / ALU"]
    C --> B["branch / branch_ne / jump / jalr"] --> PC["Next-PC logic"]
    C --> W["wb_sel"] --> WB["Three write-back MUXes"]
```

## 4. Instruction formats and immediate reconstruction

Bit-field diagrams are drawn MSB → LSB. `f3` means funct3, `f7` means funct7. All six packed structs match the exact positions in the ISA.

### 4.1 R-type — `rtype_t`

No immediate; output zero.

```mermaid
flowchart LR
    F0["f7<br/>inst[31:25]"] ~~~ F1["rs2<br/>inst[24:20]"] ~~~ F2["rs1<br/>inst[19:15]"] ~~~ F3["f3<br/>inst[14:12]"] ~~~ F4["rd<br/>inst[11:7]"] ~~~ F5["opc<br/>inst[6:0]"]
```

### 4.2 I-type — `itype_t`

Sign-extend 12 bits: −2048 … 2047.

```mermaid
flowchart LR
    F0["imm[11:0]<br/>inst[31:20]"] ~~~ F1["rs1<br/>inst[19:15]"] ~~~ F2["f3<br/>inst[14:12]"] ~~~ F3["rd<br/>inst[11:7]"] ~~~ F4["opc<br/>inst[6:0]"]
```

### 4.3 S-type — `stype_t`

Concatenate and sign-extend 12 bits: −2048 … 2047.

```mermaid
flowchart LR
    F0["imm[11:5]<br/>inst[31:25]"] ~~~ F1["rs2<br/>inst[24:20]"] ~~~ F2["rs1<br/>inst[19:15]"] ~~~ F3["f3<br/>inst[14:12]"] ~~~ F4["imm[4:0]<br/>inst[11:7]"] ~~~ F5["opc<br/>inst[6:0]"]
```

### 4.4 B-type — `btype_t`

Reorder, append a zero and sign-extend 13 bits: −4096 … 4094, even offsets.

```mermaid
flowchart LR
    F0["imm[12]<br/>inst[31]"] ~~~ F1["imm[10:5]<br/>inst[30:25]"] ~~~ F2["rs2<br/>inst[24:20]"] ~~~ F3["rs1<br/>inst[19:15]"] ~~~ F4["f3<br/>inst[14:12]"] ~~~ F5["imm[4:1]<br/>inst[11:8]"] ~~~ F6["imm[11]<br/>inst[7]"] ~~~ F7["opc<br/>inst[6:0]"]
```

### 4.5 U-type — `utype_t`

Upper 20 bits followed by twelve zeros; no extra extension in RV32I.

```mermaid
flowchart LR
    F0["imm[31:12]<br/>inst[31:12]"] ~~~ F1["rd<br/>inst[11:7]"] ~~~ F2["opc<br/>inst[6:0]"]
```

### 4.6 J-type — `jtype_t`

Reorder, append a zero and sign-extend 21 bits: −1048576 … 1048574, even offsets.

```mermaid
flowchart LR
    F0["imm[20]<br/>inst[31]"] ~~~ F1["imm[10:1]<br/>inst[30:21]"] ~~~ F2["imm[11]<br/>inst[20]"] ~~~ F3["imm[19:12]<br/>inst[19:12]"] ~~~ F4["rd<br/>inst[11:7]"] ~~~ F5["opc<br/>inst[6:0]"]
```

### Immediate generator equations

Let `i` be the raw 32-bit instruction. `sext` replicates the sign bit until the value is 32 bits wide.

| Format | Raw reconstruction | Final `decoded.imm` |
|---|---|---|
| R | — | `32'b0` |
| I | `i[31:20]` | `sext(12 bits)` |
| S | `{i[31:25],i[11:7]}` | `sext(12 bits)` |
| B | `{i[31],i[7],i[30:25],i[11:8],1'b0}` | `sext(13 bits)` |
| U | `{i[31:12],12'b0}` | 32 bits as assembled |
| J | `{i[31],i[19:12],i[20],i[30:21],1'b0}` | `sext(21 bits)` |

The B/J offsets are already **byte offsets** after reconstruction, so the datapath must not shift them a second time. For this RV32I subset without compressed instructions, legal instruction targets must also be four-byte aligned. The current RTL assumes such targets and does not raise an alignment exception.

```mermaid
flowchart LR
    I["instruction_t"] --> D{"Opcode group"}
    D -->|"OP"| R["Zero"]
    D -->|"OP_IMM / LOAD / JALR"| A["I: 12 bits"]
    D -->|"STORE"| S["S: concatenate 12 bits"]
    D -->|"BRANCH"| B["B: reorder + zero"]
    D -->|"LUI / AUIPC"| U["U: upper 20 + 12 zeros"]
    D -->|"JAL"| J["J: reorder + zero"]
    A --> E["Sign extension"]
    S --> E
    B --> E
    J --> E
    E --> O["imm 32"]
    U --> O
    R --> O
    D -->|"Other"| R
```

## 5. RTL modules and internal logic

### 5.1 `RISCV.sv` — processor top

Only exposes `clk` and `rst`. The `DATAPATH Datapath` instance returns `decoded`, `Zero_flag` and `PC`; `CONTROL Control_Unit` returns `ctrl`. These connections close the combinational control path without a combinational loop through architectural state.

```mermaid
flowchart LR
    CK["clk, rst"] --> DP["DATAPATH Datapath"]
    DP -->|"decoded"| CU["CONTROL Control_Unit"]
    CU -->|"ctrl"| DP
    DP --> MON["PC / Zero_flag<br/>internal observation"]
```

### 5.2 `COUNTER.sv` — program counter

The counter is a reusable rising-edge register with asynchronous active-high reset. In this processor both `enable` and `ld_cnt` are tied to 1, so it always loads `Next_PC` rather than incrementing by one. The increment by four is performed by a separate `ADDER`.

```mermaid
flowchart TD
    E["posedge clk or posedge rst"] --> R{"rst?"}
    R -->|"Yes"| Z["count ← 0"]
    R -->|"No"| EN{"enable?"}
    EN -->|"No"| H["Hold count"]
    EN -->|"Yes"| L{"ld_cnt?"}
    L -->|"Yes"| V["count ← load_value"]
    L -->|"No"| INC["count ← count + 1"]
```

### 5.3 `ADDER.sv` — combinational addition

Parameterized by `WIDTH`. `assign Sum = A + B;` implements modular binary addition. `PC_Adder` adds four; `Branch_Adder` adds the reconstructed byte displacement to the current PC.

```mermaid
flowchart LR
    A["A · WIDTH bits"] --> SUM["Adder"]
    B["B · WIDTH bits"] --> SUM --> Y["Sum"]
    P["PC"] --> A1["PC_Adder"]
    F["Constant 4"] --> A1 --> P4["PC_Plus4"]
    P --> A2["Branch_Adder"]
    I["decoded.imm"] --> A2 --> PI["PC_PlusImm"]
```

### 5.4 `INSTMEM.sv` — instruction memory

During reset, `$readmemh("inst.mem", memory)` loads the hex words. Reads are asynchronous. The `adr[31:2]` word index discards the low two byte-offset bits; PC 0, 4 and 8 select words 0, 1 and 2. There is no runtime instruction write port.

```mermaid
flowchart LR
    F["inst.mem"] -->|"reset: readmemh"| M["memory · 8192 × 32"]
    PC["adr = PC"] --> IX["adr[31:2]"] --> M
    M -->|"asynchronous read"| I["inst / Raw_Instruction"]
```

### 5.5 `INSTDEC.sv` — instruction decoder

The first assignments expose the fixed physical bit positions of the instruction. A combinational case statement identifies its format and reconstructs the immediate. `decoded = '0` and `INVALID_TYPE` provide defaults; `format` recognition is not equivalent to validating an executable instruction.

```mermaid
flowchart TD
    I["inst : instruction_t"] --> F["Read fixed bit fields"]
    F --> OPC["opc"]
    F --> REG["rs1 / rs2 / rd"]
    F --> FN["f3 / f7 / shamt"]
    OPC --> C{"case opc"}
    C --> IF["format enum"]
    C --> IMM["Immediate reconstruction"]
    OPC --> D["decoded_instr_t"]
    REG --> D
    FN --> D
    IF --> D
    IMM --> D
```

### 5.6 `RF.sv` — register file

Two independent combinational read ports feed the ALU and store-data path. A single write port commits on the rising edge, provided `write_enable` is true and the destination is not `x0`. Reset clears all words. The read ports also explicitly return zero when their address is zero.

```mermaid
flowchart LR
    A1["read_addr_1"] --> R1["Read port 1 / x0 override"] --> D1["read_data_1"]
    A2["read_addr_2"] --> R2["Read port 2 / x0 override"] --> D2["read_data_2"]
    M["memory · 32 × 32"] --> R1
    M --> R2
    WA["write_addr"] --> G{"write_enable AND rd != 0"}
    WE["write_enable"] --> G
    WD["write_data"] --> W["Rising-edge write"]
    G --> W --> M
    RST["rst"] -->|"clear all words"| M
```

### 5.7 `MUX.sv` — two-to-one multiplexer

The `WIDTH` parameter sets data width, and `SEL_WIDTH` defaults to one. `Sel=0` selects A, `Sel=1` selects B, and the default case outputs zero. Six instances are used in the datapath: one operand MUX, two PC MUXes, and three write-back MUXes.

```mermaid
flowchart LR
    A["A"] --> M{"Sel"}
    B["B"] --> M
    S["Sel"] -.-> M
    M -->|"0: A / 1: B / default: 0"| Y["Y"]
```

### 5.8 `ALU.sv` — arithmetic logic unit

`ALU` receives `A_in`, `B_in` and the 3-bit `alu_func`; it returns `Alu_result` and `Zero_flag`. ADD and SUB wrap modulo 2³². AND, OR and XOR operate bitwise. SLT uses signed comparison and returns the integer 0 or 1, not a 32-bit all-ones mask.

```mermaid
flowchart LR
    A["A_in"] --> OPS["Arithmetic / logic expressions"]
    B["B_in"] --> OPS
    OPS --> ADD["A + B"] & SUB["A - B"] & AND["A &amp; B"] & OR["A OR B"] & XOR["A XOR B"] & SLT["signed A &lt; signed B"]
    ADD --> SEL{"alu_func"}
    SUB --> SEL
    AND --> SEL
    OR --> SEL
    XOR --> SEL
    SLT --> SEL
    F["alu_func · 3 bits"] -.-> SEL
    SEL --> RES["Alu_result"] --> Z["Equals zero? / Zero_flag"]
```

This is a functional view of the `case` statement, not a claim that synthesis necessarily creates six independent arithmetic circuits.

### 5.9 `DATAMEM.sv` — word data memory

The data memory uses the ALU result as a byte address, reads combinationally, and writes on a rising edge with `write_enable=1`. Reset loads `data.mem`. `SW` uses nonblocking assignment and `LW` reads an entire 32-bit word. No byte enables or subword accesses are implemented.

```mermaid
flowchart LR
    A["adr / Alu_result"] --> I["adr[31:2]"] --> M["memory · 8192 × 32"]
    F["data.mem"] -->|"reset: readmemh"| M
    D["write_data / Read_Data2"] --> W["Rising-edge write"]
    E["write_enable"] -.-> W
    W --> M
    M -->|"asynchronous read"| R["read_data / Memory_Data"]
```

### 5.10 `CONTROLLER.sv` — module `CONTROL`

The controller first clears the control bundle and chooses `ADD` and `WB_ALU` as default enum values. It decodes `opc`, then checks `f3` and (for R-type) `f7`. Only the supported encodings enable writes or branches. Unrecognized instructions have no register/memory write or jump; they advance to PC+4 rather than trapping.

```mermaid
flowchart TD
    I["decoded"] --> D["Defaults: ctrl = 0<br/>alu_func = ADD, wb_sel = WB_ALU"] --> OPC{"opc"}
    OPC -->|"OP"| R["Match f7 + f3<br/>ADD SUB AND OR SLT"]
    OPC -->|"OP_IMM"| IMM["Match f3<br/>ADDI XORI ORI SLTI"]
    OPC -->|"LOAD / STORE"| LS["Check f3 = 010<br/>LW / SW"]
    OPC -->|"BRANCH"| B["Check f3 = 000 or 001<br/>BEQ / BNE"]
    OPC -->|"JAL"| J["Jump / WB_PC4"]
    OPC -->|"JALR"| JR["Check f3 = 000<br/>ALU target / WB_PC4"]
    OPC -->|"LUI"| U["WB_IMM"]
    OPC -->|"Other"| N["No side effects"]
    R --> OUT["ctrl : control_t"]
    IMM --> OUT
    LS --> OUT
    B --> OUT
    J --> OUT
    JR --> OUT
    U --> OUT
    N --> OUT
```

### 5.11 `DATAPATH.sv` — control of ALU operands

`ALU_A` does not exist as a separate MUX output: `Read_Data1` feeds A directly. B is selected from `Read_Data2` or `decoded.imm`.

```mermaid
flowchart LR
    R1["Read_Data1"] --> A["ALU A"]
    R2["Read_Data2"] --> M{"ALU_B_MUX"}
    I["decoded.imm"] --> M
    C["ctrl.alu_src_b"] -.-> M
    M --> B["ALU B"]
```

### 5.12 `DATAPATH.sv` — next-PC network

```systemverilog
assign Branch_Taken = ctrl.branch & (Zero_flag ^ ctrl.branch_ne);
assign Take_Target = Branch_Taken | ctrl.jump;
assign PC_JALR = {Alu_result[PC_WIDTH-1:1], 1'b0};
```

| Condition | Branch_MUX | JALR_MUX | Next_PC |
|---|---|---|---|
| Sequential / branch not taken | A | A | PC + 4 |
| Taken BEQ/BNE or JAL | B | A | PC + imm |
| JALR | B (not used) | B | (rs1 + imm) with bit 0 cleared |

```mermaid
flowchart LR
    Z["Zero_flag"] --> XOR["XOR"]
    NE["branch_ne"] --> XOR --> AND["AND"]
    BR["branch"] --> AND --> BT["Branch_Taken"] --> OR["OR"]
    J["jump"] --> OR --> TT["Take_Target"]
    P4["PC_Plus4"] --> BM{"Branch_MUX"}
    PI["PC_PlusImm"] --> BM
    TT -.-> BM
    BM --> JM{"JALR_MUX"}
    ALU["Alu_result"] --> MASK["bit 0 = 0"] --> JM
    JR["jalr"] -.-> JM
    JM --> NPC["Next_PC"]
```

### 5.13 `DATAPATH.sv` — write-back network

Three two-input MUXes implement the four-way selection. `wb_sel[0]` drives the first two MUXes; `wb_sel[1]` drives the final MUX. LUI bypasses the ALU entirely on the architecturally active write-back path.

```mermaid
flowchart LR
    A["Alu_result"] -->|"A"| M0{"WB_MUX0"}
    D["Memory_Data"] -->|"B"| M0
    P["PC_Plus4"] -->|"A"| M1{"WB_MUX1"}
    I["decoded.imm"] -->|"B"| M1
    M0 -->|"WB_0"| M2{"WB_MUX2"}
    M1 -->|"WB_1"| M2
    B0["wb_sel[0]"] -.-> M0
    B0 -.-> M1
    B1["wb_sel[1]"] -.-> M2
    M2 --> W["Write_Back"] --> RF["Register_File"]
```

## 6. Control signals and instruction encodings

The table lists actual controller outputs, including deterministic defaults for architecturally unused paths. `RW` = reg_write, `MW` = mem_write, `Bsrc` = alu_src_b, `Br` = branch, `NE` = branch_ne, `J` = jump, `JR` = jalr. Hex opcodes and funct7 are ISA values; ALU and WB symbols are internal enum values.

| Instruction | Type | opc | f3 | f7 | RW | MW | Bsrc | ALU | Br | NE | J | JR | WB |
|---|---|---|---|---|:-:|:-:|:-:|---|:-:|:-:|:-:|:-:|---|
| ADD | R | 33 | 000 | 00 | 1 | 0 | 0 | ADD | 0 | 0 | 0 | 0 | ALU |
| SUB | R | 33 | 000 | 20 | 1 | 0 | 0 | SUB | 0 | 0 | 0 | 0 | ALU |
| AND | R | 33 | 111 | 00 | 1 | 0 | 0 | AND | 0 | 0 | 0 | 0 | ALU |
| OR | R | 33 | 110 | 00 | 1 | 0 | 0 | OR | 0 | 0 | 0 | 0 | ALU |
| SLT | R | 33 | 010 | 00 | 1 | 0 | 0 | SLT | 0 | 0 | 0 | 0 | ALU |
| LW | I | 03 | 010 | — | 1 | 0 | 1 | ADD | 0 | 0 | 0 | 0 | MEM |
| ADDI | I | 13 | 000 | — | 1 | 0 | 1 | ADD | 0 | 0 | 0 | 0 | ALU |
| XORI | I | 13 | 100 | — | 1 | 0 | 1 | XOR | 0 | 0 | 0 | 0 | ALU |
| ORI | I | 13 | 110 | — | 1 | 0 | 1 | OR | 0 | 0 | 0 | 0 | ALU |
| SLTI | I | 13 | 010 | — | 1 | 0 | 1 | SLT | 0 | 0 | 0 | 0 | ALU |
| JALR | I | 67 | 000 | — | 1 | 0 | 1 | ADD | 0 | 0 | 1 | 1 | PC4 |
| SW | S | 23 | 010 | — | 0 | 1 | 1 | ADD | 0 | 0 | 0 | 0 | ALU |
| JAL | J | 6F | — | — | 1 | 0 | 0 | ADD | 0 | 0 | 1 | 0 | PC4 |
| BEQ | B | 63 | 000 | — | 0 | 0 | 0 | SUB | 1 | 0 | 0 | 0 | ALU |
| BNE | B | 63 | 001 | — | 0 | 0 | 0 | SUB | 1 | 1 | 0 | 0 | ALU |
| LUI | U | 37 | — | — | 1 | 0 | 0 | ADD | 0 | 0 | 0 | 0 | IMM |

`reg_write` denotes a request to the RF; writes to x0 are suppressed inside RF. The ALU and memory read paths may still evaluate when not selected, but no unintended architectural state is written.

## 7. Individual instruction datapaths

Each instruction has its own active-path diagram and a concrete example. All diagrams share the fetch path `PC → INSTMEM → INSTDEC`. A green node identifies an architectural update at the next rising edge; dashed arrows represent control or branch conditions. Inactive datapath wiring is intentionally omitted from the focused diagrams (the full hardware is shown in Section 2). The examples are illustrative, not additional claims of RTL test coverage.

Notation: `R[n]` means the value stored in register xn; `M[address]` denotes a 32-bit word at a byte address. Examples of jumps and branches use numeric PC-relative byte offsets, with aligned targets.

### 7.1 `ADD` — R-type

**Assembly:** `add x5, x6, x7` · **Machine word:** `0x007302B3`

**Operation:** `R[6] + R[7]`. **Example:** R[6] = 10, R[7] = 3 → R[5] = 13.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: add"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.2 `SUB` — R-type

**Assembly:** `sub x5, x6, x7` · **Machine word:** `0x407302B3`

**Operation:** `R[6] - R[7]`. **Example:** R[6] = 10, R[7] = 3 → R[5] = 7.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=SUB`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: subtract"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.3 `AND` — R-type

**Assembly:** `and x5, x6, x7` · **Machine word:** `0x007372B3`

**Operation:** `R[6] bitwise AND R[7]`. **Example:** R[6] = 0xC, R[7] = 0xA → R[5] = 0x8.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=AND`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: bitwise AND"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.4 `OR` — R-type

**Assembly:** `or x5, x6, x7` · **Machine word:** `0x007362B3`

**Operation:** `R[6] bitwise OR R[7]`. **Example:** R[6] = 0xC, R[7] = 0xA → R[5] = 0xE.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=OR`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: bitwise OR"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.5 `SLT` — R-type

**Assembly:** `slt x5, x6, x7` · **Machine word:** `0x007322B3`

**Operation:** `signed(R[6]) < signed(R[7]) ? 1 : 0`. **Example:** R[6] = -7, R[7] = 3 → R[5] = 1.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=SLT`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: signed less-than"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.6 `LW` — I-type

**Assembly:** `lw x5, 4(x6)` · **Machine word:** `0x00432283`

**Operation:** `R[5] ← M[R[6] + 4]`. **Example:** R[6] = 8, M[12] = -30 → R[5] = -30.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=1`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_MEM`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: add address"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU -->|"byte address"| DM["DATAMEM: read word"]
    DM --> WB["WB MUX tree: 01 / MEM"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.7 `ADDI` — I-type

**Assembly:** `addi x5, x6, -10` · **Machine word:** `0xFF630293`

**Operation:** `R[6] + sext(-10)`. **Example:** R[6] = 20 → R[5] = 10.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=1`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: add"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.8 `XORI` — I-type

**Assembly:** `xori x5, x6, -1` · **Machine word:** `0xFFF34293`

**Operation:** `R[6] XOR sext(-1)`. **Example:** R[6] = 0x12345678 → R[5] = 0xEDCBA987.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=1`, `alu_func=XOR`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: bitwise XOR"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.9 `ORI` — I-type

**Assembly:** `ori x5, x6, 3` · **Machine word:** `0x00336293`

**Operation:** `R[6] OR sext(3)`. **Example:** R[6] = 0x8 → R[5] = 0xB.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=1`, `alu_func=OR`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: bitwise OR"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.10 `SLTI` — I-type

**Assembly:** `slti x5, x6, -2` · **Machine word:** `0xFFE32293`

**Operation:** `signed(R[6]) < signed(sext(-2)) ? 1 : 0`. **Example:** R[6] = -7 → R[5] = 1.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=1`, `alu_func=SLT`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: signed less-than"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> WB["WB MUX tree: 00 / ALU"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.11 `JALR` — I-type

**Assembly:** `jalr x5, 5(x6)` · **Machine word:** `0x005302E7`

**Operation:** `R[5] ← PC + 4; PC ← (R[6] + 5) & ~1`. **Example:** PC = 0x100, R[6] = 0x200 → R[5] = 0x104, PC = 0x204.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=1`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=1`, `jalr=1`, `wb_sel=WB_PC4`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: add address"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ALU --> MASK["Clear bit 0"] --> JM["JALR_MUX: B"] --> NPC["PC update"]
    CU -.->|"jalr"| JM
    PC --> P4["PC_Adder: PC + 4"]
    P4 --> WB["WB MUX tree: 10 / PC4"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

### 7.12 `SW` — S-type

**Assembly:** `sw x5, 8(x6)` · **Machine word:** `0x00532423`

**Operation:** `M[R[6] + 8] ← R[5]`. **Example:** R[6] = 8, R[5] = -7 → M[16] = -7.

**Control:** `reg_write=0`, `mem_write=1`, `alu_src_b=1`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: add address"]
    ID --> I["decoded.imm"]
    I -->|"sel = 1"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"store data"| DM["DATAMEM: write word"]
    ALU -->|"byte address"| DM
    CU -.->|"mem_write"| DM
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,DM commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.13 `JAL` — J-type

**Assembly:** `jal x5, 16` · **Machine word:** `0x010002EF`

**Operation:** `R[5] ← PC + 4; PC ← PC + 16`. **Example:** PC = 0x100 → R[5] = 0x104, PC = 0x110.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=1`, `jalr=0`, `wb_sel=WB_PC4`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID --> I["decoded.imm"]
    PC --> P4["PC_Adder: PC + 4"]
    P4 --> WB["WB MUX tree: 10 / PC4"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> PT["Branch_Adder: PC + imm"]
    I --> PT --> BM["Branch_MUX: B"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    CU -.->|"jump"| BM
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** exercised by the verified sorting program. The sorting program uses `rd=x0`; the link-register write in this example is not yet independently verified.

### 7.14 `BEQ` — B-type

**Assembly:** `beq x6, x7, 16` · **Machine word:** `0x00730863`

**Operation:** `PC ← PC + 16 if R[6] = R[7], else PC + 4`. **Example:** PC = 0x100, equal → 0x110; unequal → 0x104.

**Control:** `reg_write=0`, `mem_write=0`, `alu_src_b=0`, `alu_func=SUB`, `branch=1`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: subtract"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ID --> I["decoded.imm"]
    ALU --> Z["Zero_flag"]
    Z --> B["Branch_Taken: branch AND (Z XOR NE)"]
    CU -.-> B
    B -.->|"Take_Target"| BM{"Branch_MUX"}
    PC --> P4["PC + 4"] -->|"A: not taken"| BM
    PC --> PT["PC + imm"]
    I --> PT -->|"B: taken"| BM
    BM --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.15 `BNE` — B-type

**Assembly:** `bne x6, x7, -8` · **Machine word:** `0xFE731CE3`

**Operation:** `PC ← PC - 8 if R[6] != R[7], else PC + 4`. **Example:** PC = 0x100, unequal → 0xF8; equal → 0x104.

**Control:** `reg_write=0`, `mem_write=0`, `alu_src_b=0`, `alu_func=SUB`, `branch=1`, `branch_ne=1`, `jump=0`, `jalr=0`, `wb_sel=WB_ALU`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID -->|"rs1"| R1["RF: R[rs1]"]
    R1 --> ALU["ALU: subtract"]
    ID -->|"rs2"| R2["RF: R[rs2]"]
    R2 -->|"sel = 0"| MX["ALU_B_MUX"]
    MX --> ALU
    CU -.-> MX
    CU -.-> ALU
    ID --> I["decoded.imm"]
    ALU --> Z["Zero_flag"]
    Z --> B["Branch_Taken: branch AND (Z XOR NE)"]
    CU -.-> B
    B -.->|"Take_Target"| BM{"Branch_MUX"}
    PC --> P4["PC + 4"] -->|"A: not taken"| BM
    PC --> PT["PC + imm"]
    I --> PT -->|"B: taken"| BM
    BM --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC commit;
```

**RTL coverage:** exercised by the verified sorting program.

### 7.16 `LUI` — U-type

**Assembly:** `lui x5, 0x12345` · **Machine word:** `0x123452B7`

**Operation:** `R[5] ← 0x12345 << 12`. **Example:** R[5] = 0x12345000.

**Control:** `reg_write=1`, `mem_write=0`, `alu_src_b=0`, `alu_func=ADD`, `branch=0`, `branch_ne=0`, `jump=0`, `jalr=0`, `wb_sel=WB_IMM`.

```mermaid
flowchart LR
    PC["PC"] --> IM["INSTMEM"] --> ID["INSTDEC"]
    ID --> CU["CONTROL"]
    ID --> I["decoded.imm"]
    I --> WB["WB MUX tree: 11 / IMM"] --> RD["RF: write rd"]
    ID -->|"rd"| RD
    CU -.-> WB
    CU -.-> RD
    PC --> P4["PC_Adder: PC + 4"] --> BM["Branch_MUX: A"] --> JM["JALR_MUX: A"] --> NPC["PC update"]
    classDef commit fill:#def5e6,stroke:#27824b,color:#143821;
    class NPC,RD commit;
```

**RTL coverage:** implemented and included in the controller, but not independently verified by the reported sorting run.

## 8. Assembler

`assembler/assembly_to_machine.py` is a dependency-free Python 3 program. It accepts only the 16 supported mnemonics, registers `x0` through `x31`, decimal/hex/binary/octal integers, labels and comments (`#`, `//`, `;`). No pseudoinstructions, ABI register aliases, relocations or assembler directives are implemented. The output is one uppercase eight-digit hexadecimal machine word per line, directly compatible with `$readmemh`.

### 8.1 Two-pass algorithm

```mermaid
flowchart TD
    S["Assembly source"] --> P1["Pass 1: strip comments, normalize case"]
    P1 --> L{"Label present?"}
    L -->|"Yes"| LT["Validate and record label → byte PC"] --> INST{"Instruction remaining?"}
    L -->|"No"| INST
    INST -->|"Yes"| ADD["Record line number, PC, text<br/>PC += 4"]
    INST -->|"No"| MORE{"More lines?"}
    ADD --> MORE
    MORE -->|"Yes"| P1
    MORE -->|"No"| P2["Pass 2: resolve labels and encode each instruction"]
    P2 --> VALID{"All instructions valid?"}
    VALID -->|"No"| ERR["Report error with source line"]
    VALID -->|"Yes"| CAP{"At most 8192 words?"}
    CAP -->|"No"| ERR
    CAP -->|"Yes"| O["Write inst.mem: 8 hex digits per word"]
```

### 8.2 Data structures and functions

| Python symbol | Role |
|---|---|
| `R_TYPE` | Dictionary: mnemonic → `(funct3, funct7)` |
| `I_TYPE`, `B_TYPE` | Dictionary: mnemonic → funct3 |
| `labels` | Dictionary: label → byte address |
| `instructions` | List of `(line_no, pc, line)` tuples |
| `words` | List of encoded 32-bit integers |
| `reg(text)` | Validates and returns register index |
| `number(text)` | Parses signed decimal or prefixed integer |
| `signed_imm(value, bits)` | Checks signed range, masks to two's complement |
| `i_type(...)` | Packs a 12-bit immediate with rs1, funct3, rd, opcode |
| `offset(target, pc, labels, bits)` | Computes PC-relative label displacement or uses a numeric displacement; checks even alignment and range |
| `encode(line, pc, labels)` | Parses operands and packs one instruction |
| `assemble(source)` | Executes both passes and attaches line numbers to encoding errors |
| Main entry point | Reads source, enforces 8192-word capacity, writes memory image |

```mermaid
flowchart LR
    MAIN["CLI main"] --> ASM["assemble"]
    ASM --> LABELS["labels dict"]
    ASM --> LIST["instructions list"]
    ASM --> ENC["encode"]
    ENC --> REG["reg"] & NUM["number"] & IT["i_type"] & OFF["offset"]
    ENC --> SI["signed_imm"]
    IT --> SI
    OFF --> NUM
    OFF --> SI
    ENC --> WORDS["words list"] --> MAIN
```

### 8.2.1 Operand parsing — `reg()` and `number()`

```mermaid
flowchart LR
    R["Register token"] --> V{"Matches x0 through x31?"}
    V -->|"Yes"| RI["Strip x; convert digits to int"]
    V -->|"No"| E["ValueError"]
    N["Number token"] --> B{"0x / 0b / 0o prefix?"}
    B -->|"Yes"| P["int(text, 0)"]
    B -->|"No"| D["int(text)"]
    P --> I["Integer value"]
    D --> I
```

### 8.2.2 Immediate validation — `signed_imm()`

```mermaid
flowchart LR
    A["value, bits"] --> B{"Within signed range?"}
    B -->|"No"| X["ValueError"]
    B -->|"Yes"| M["Mask with 2^bits - 1"] --> O["Fixed-width two's-complement field"]
```

### 8.2.3 PC-relative displacement — `offset()`

```mermaid
flowchart TD
    T["target, pc, labels, bits"] --> Q{"Label in dictionary?"}
    Q -->|"Yes"| L["value = labels[target] - pc"]
    Q -->|"No"| N["value = number(target)"]
    L --> C{"value is even?"}
    N --> C
    C -->|"No"| E["ValueError"]
    C -->|"Yes"| S["signed_imm(value, bits)"] --> O["Encoded displacement"]
```

### 8.2.4 Encoding dispatch — `encode()` and `i_type()`

```mermaid
flowchart TD
    S["One assembly line"] --> T["Split mnemonic and operands"] --> C{"Mnemonic group"}
    C -->|"R"| R["Pack f7, rs2, rs1, f3, rd, opc"]
    C -->|"Immediate / LW / JALR"| I["i_type: validate imm12; pack fields"]
    C -->|"SW"| SW["Split imm12 into high 7 and low 5"]
    C -->|"BEQ / BNE"| B["offset; rearrange B immediate bits"]
    C -->|"JAL"| J["offset; rearrange J immediate bits"]
    C -->|"LUI"| U["Check upper immediate range; pack U fields"]
    C -->|"Other"| E["ValueError"]
    R --> W["32-bit machine word"]
    I --> W
    SW --> W
    B --> W
    J --> W
    U --> W
```

### 8.3 Instruction encoding

The assembler performs the inverse of `INSTDEC`: it places each field at its required bit position using shift and OR operations. For R-type:

```python
word = (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x33
```

For I-type:

```python
word = (imm12 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opcode
```

The S, B and J formats split and rearrange their immediate fields as shown in Section 4. LUI packs a 20-bit upper immediate. For labels, `offset = target_address - current_pc`; numeric branch/jump operands are treated as byte offsets directly. Although the assembler accepts any even B/J offset allowed by their encoding, this non-compressed processor should only execute four-byte-aligned targets.

```mermaid
flowchart LR
    A["add x5, x6, x7"] --> P["opcode=0x33<br/>rd=5, rs1=6, rs2=7<br/>f3=0, f7=0"] --> B["Shift and OR fields"] --> C["007302B3"] --> M["inst.mem"]
    M --> D["INSTMEM / INSTDEC"] --> E["Same original fields"]
```

## 9. Sorting program

`assembler/sort.s` performs an in-place, ascending bubble sort of 20 signed 32-bit integers at byte address zero. It uses only eight instruction mnemonics and six writable registers. Signed `SLT` correctly handles negative and positive operands, including INT_MIN and INT_MAX.

### 9.1 Register allocation

| Register | Meaning |
|---|---|
| x0 | Constant zero |
| x1 | Number of comparisons remaining in the current outer pass |
| x2 | Byte pointer to current pair |
| x3 | Inner-loop remaining comparison count |
| x4 | Left element |
| x5 | Right element |
| x6 | Signed comparison result, 0 or 1 |

### 9.2 Algorithm flow

```mermaid
flowchart TD
    START["x1 = 19"] --> OUT["Outer: x2 = 0, x3 = x1"]
    OUT --> LOAD["LW: read A[j] and A[j+1]"]
    LOAD --> CMP["SLT: x6 = signed right &lt; signed left"]
    CMP --> BEQ{"x6 == 0?"}
    BEQ -->|"No"| SW["SW twice: swap words"]
    BEQ -->|"Yes"| NEXT["x2 += 4; x3 -= 1"]
    SW --> NEXT
    NEXT --> IN{"x3 != 0?"}
    IN -->|"Yes"| LOAD
    IN -->|"No"| DEC["x1 -= 1"]
    DEC --> O{"x1 != 0?"}
    O -->|"Yes"| OUT
    O -->|"No"| HALT["JAL x0, end<br/>PC remains at 0x38"]
    HALT --> HALT
```

### 9.3 Source program and encoded instruction addresses

```asm
addi x1, x0, 19
outer:
    addi x2, x0, 0
    add  x3, x1, x0
inner:
    lw   x4, 0(x2)
    lw   x5, 4(x2)
    slt  x6, x5, x4
    beq  x6, x0, no_swap
    sw   x5, 0(x2)
    sw   x4, 4(x2)
no_swap:
    addi x2, x2, 4
    addi x3, x3, -1
    bne  x3, x0, inner
    addi x1, x1, -1
    bne  x1, x0, outer
end:
    jal  x0, end
```

| Byte PC | Hex word | Instruction |
|---:|---|---|
| `0x00` | `01300093` | `addi x1, x0, 19` |
| `0x04` | `00000113` | `addi x2, x0, 0` |
| `0x08` | `000081B3` | `add  x3, x1, x0` |
| `0x0C` | `00012203` | `lw   x4, 0(x2)` |
| `0x10` | `00412283` | `lw   x5, 4(x2)` |
| `0x14` | `0042A333` | `slt  x6, x5, x4` |
| `0x18` | `00030663` | `beq  x6, x0, no_swap` |
| `0x1C` | `00512023` | `sw   x5, 0(x2)` |
| `0x20` | `00412223` | `sw   x4, 4(x2)` |
| `0x24` | `00410113` | `addi x2, x2, 4` |
| `0x28` | `FFF18193` | `addi x3, x3, -1` |
| `0x2C` | `FE0190E3` | `bne  x3, x0, inner` |
| `0x30` | `FFF08093` | `addi x1, x1, -1` |
| `0x34` | `FC0098E3` | `bne  x1, x0, outer` |
| `0x38` | `0000006F` | `jal  x0, end` |

The terminal `jal x0, end` is a deliberate self-loop, not a hardware halt instruction. The RF suppresses its write to x0. The expected program-end PC is `0x38`.

## 10. Testbench and verified results

### 10.1 `Testbench.sv` — self-checking verification

A 10 ns clock is generated by `always #5 clk = ~clk` with `timescale 1ns/1ps`. The testbench loads its own copy of `data.mem`, asserts reset, checks actual initial memory, and computes an independent signed **selection sort** reference. The RTL runs the **bubble sort** program; using different algorithms makes the comparison independent of the program's implementation.

```mermaid
flowchart TD
    S["Load original array / assert reset"] --> I{"Actual memory matches input?"}
    I -->|"No"| FAIL["FAIL / fatal"]
    I -->|"Yes"| REF["Copy array; signed selection sort"]
    REF --> R["Release reset; cycles = 0"]
    R --> P{"PC == 0x38?"}
    P -->|"No"| T{"cycles &lt; 3000?"}
    T -->|"Yes"| C["Wait falling edge; cycles++"] --> P
    T -->|"No"| FAIL
    P -->|"Yes"| H{"PC stays at 0x38 for 2 more cycles?"}
    H -->|"No"| FAIL
    H -->|"Yes"| M["Print and compare all 20 actual words"]
    M --> X{"All words match and x0 == 0?"}
    X -->|"No"| FAIL
    X -->|"Yes"| PASS["PASS / finish"]
```

### 10.2 Actual Icarus simulation result

The following results are taken from the successful terminal log supplied during development, not a hypothetical simulation. The initial data are shown alongside the verified final order.

| Index | Byte address | Before (signed) | After / expected (signed) | After (hex) |
|---:|---:|---:|---:|---|
| 0 | 0 | 15 | -2147483648 | `80000000` |
| 1 | 4 | -7 | -100 | `FFFFFF9C` |
| 2 | 8 | 42 | -30 | `FFFFFFE2` |
| 3 | 12 | 0 | -12 | `FFFFFFF4` |
| 4 | 16 | -12 | -7 | `FFFFFFF9` |
| 5 | 20 | 8 | -4 | `FFFFFFFC` |
| 6 | 24 | 3 | -1 | `FFFFFFFF` |
| 7 | 28 | -1 | 0 | `00000000` |
| 8 | 32 | 25 | 2 | `00000002` |
| 9 | 36 | 9 | 3 | `00000003` |
| 10 | 40 | -30 | 5 | `00000005` |
| 11 | 44 | 17 | 5 | `00000005` |
| 12 | 48 | 5 | 8 | `00000008` |
| 13 | 52 | 5 | 9 | `00000009` |
| 14 | 56 | -4 | 15 | `0000000F` |
| 15 | 60 | 100 | 17 | `00000011` |
| 16 | 64 | -100 | 25 | `00000019` |
| 17 | 68 | 2 | 42 | `0000002A` |
| 18 | 72 | 2147483647 | 100 | `00000064` |
| 19 | 76 | -2147483648 | 2147483647 | `7FFFFFFF` |

```text
Cycles to end: 1609
PASS: All 20 elements sorted correctly.
Testbench.sv:83: $finish called at 16130000 (1ps)
```

| Metric | Value |
|---|---:|
| Static instructions | 15 |
| Array elements | 20 |
| Pair comparisons | 190 |
| Cycles to first arrival at terminal PC | 1609 |
| Clock period used in simulation | 10 ns |
| Time for those cycles | 16.09 µs |
| Final simulation timestamp | 16.13 µs |
| Data mismatches | 0 |

The 10 ns clock is a simulation setting, **not** a verified 100 MHz hardware timing result.

### 10.3 Instruction coverage

| Exercised in actual sorting simulation | Implemented but not independently tested in that run |
|---|---|
| ADD, SLT, LW, ADDI, SW, BEQ, BNE, JAL | SUB, AND, OR, XORI, ORI, SLTI, JALR, LUI |

JAL was exercised with `rd=x0`, so the link write to a nonzero register still needs an independent test. A successful sorting run is not proof of exhaustive ISA or corner-case correctness.

### 10.4 Observing the processor

| Signal / hierarchy (under `Testbench.dut`) | Meaning |
|---|---|
| `PC` | Current instruction byte address |
| `Datapath.Raw_Instruction` | Fetched instruction word |
| `decoded` | 72-bit decoded field bundle |
| `ctrl` | 12-bit control bundle |
| `Datapath.Read_Data1`, `Datapath.Read_Data2` | RF operand values |
| `Datapath.ALU_B`, `Datapath.Alu_result`, `Datapath.Zero_flag` | ALU inputs and result |
| `Datapath.Branch_Taken`, `Datapath.Take_Target`, `Datapath.Next_PC` | PC decision |
| `Datapath.Write_Back` | Value selected for register write |
| `Datapath.Register_File.memory` | Architectural register words |
| `Datapath.Data_Memory.memory` | Data words |

## 11. Limits and design decisions

- This is a 16-instruction educational RV32I subset, not a complete RV32I implementation. No interrupts, traps, CSR instructions, subword accesses, pipeline, cache or compressed instructions are implemented.
- Unsupported opcodes or funct combinations normally cause no side effects and advance PC by four. Decoder format recognition alone does not establish legality.
- Legal word accesses must be aligned and in range. The memory index uses all high address bits rather than wrapping at the 8192-word boundary. There is no architectural misalignment or bounds exception; JALR only clears bit 0 as specified by its instruction semantics.
- Memory files contain 15 instruction words and 20 data words. Icarus warns because the arrays have 8192 entries; uninitialized words can remain unknown. Reset reloads both files, possibly at multiple clock edges while asserted.
- The Icarus `constant selects in always_*` messages concern conservative sensitivity lists. Missing time units in RTL modules and `$readmemh` inside `always_ff` also produce warnings. The observed simulation passed despite these messages.
- Synthesis and physical timing have not been verified. In particular, reset-time file loading is simulation-oriented and should be reconsidered for portable FPGA/ASIC synthesis.
- Configuration types and symbolic instruction fields aid maintenance; they do not imply extra hardware merely by existing. The design is modular, but changing `XLEN` alone would not create a compliant RV64I processor.

### References

- CA2 computer architecture assignment: required instruction subset, structural datapath, combinational controller and ascending sort of 20 signed integers.
- [RISC-V Unprivileged ISA — RV32I Base Integer Instruction Set](https://docs.riscv.org/reference/isa/unpriv/rv32.html)
- Project RTL, Python assembler, memory images and the recorded successful Icarus Verilog simulation.

> Diagrams use Mermaid and render directly on GitHub in Markdown preview. They are editable architectural views of this implementation, not gate-level synthesis schematics.
