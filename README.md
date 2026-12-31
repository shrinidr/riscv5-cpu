# RV32I RISC-V CPU in SystemVerilog

A 32-bit RISC-V (RV32I) CPU built from scratch in SystemVerilog. It has a multi-cycle FSM datapath and an AXI4-Lite memory interface to Xilinx BRAM.

## Design

- **Datapath:** a multi-cycle FSM (`READY → FETCHING → EXEC`, plus load, store, and branch states, and `HALT` on `ebreak`).
- **Decoder and immediate generator:** handle R, I, U (`lui`), S, and B-type formats (26 instructions).
- **ALU:** a custom unit (`alu_file.sv`) with error signaling for invalid operations.
- **Register file:** 32 × 32-bit (`reg_file.sv`), with `x0` hardwired to zero.
- **Memory interface:** an AXI4-Lite manager over memory-mapped BRAM, which serves as unified instruction and data memory. It handles:
  - independent AW/W handshakes
  - byte-lane write strobes for `sb`, `sh`, and `sw`
  - `lw`, sign-extended `lb` and `lh`, and zero-extended `lhu`
- **Branches:** `beq`, `bne`, `blt`, and `bge`.

## Repository layout

| Path | Contents |
|------|----------|
| `rtl/control_file.sv` | CPU top level: FSM, decoder, immediate generation, AXI4-Lite manager, load/store/branch logic |
| `rtl/alu_file.sv` | ALU |
| `rtl/reg_file.sv` | Register file |
| `tb/tb_check.sv` | Self-checking test harness: streams a flat binary into BRAM over AXI, runs until `ebreak`, and checks all 32 registers against reference values |
| `tb/cpu_bram_tb.sv` | Full-program testbench using `programs/lab4_binary.hex` |
| `tb/lw_tb.sv`, `tb/store_tb.sv`, `tb/branch_tb.sv` | Directed tests for loads, stores and byte strobes, and branches |
| `programs/` | Test program (RISC-V assembly and flat hex binary) |
| `results/benchmark_results.txt` | Cycle-level performance counters from simulation |

## Simulation

The testbenches were run in the Vivado simulator (xsim). They expect a Xilinx **AXI BRAM Controller** IP instance named `axi_bram_ctrl_0`, connected to a Block Memory Generator BRAM (`tb_check.sv` uses `axi_bram_lab3`). Generate these IPs in Vivado, add the `rtl/` and `tb/` sources, and place the `.hex` program in the simulation working directory.

## Performance

These are the results for a bubble sort (376 instructions retired) in simulation at 100 MHz, compared with the open-source PicoRV32 core on the same AXI BRAM setup:

| Core | Cycles | CPI | Bus-busy cycles |
|------|--------|-----|-----------------|
| This CPU | 1,595 | ~4.2 | 1,012 (63%) |
| PicoRV32 | 2,139 | ~5.7 | 1,139 |

This CPU finishes the sort in about 25% fewer cycles than PicoRV32. The memory bus is busy 63% of the time, so memory access, not compute, is the main bottleneck.

Full counters (instruction fetches, AXI read/write beats, branches taken, loads and stores) are in `results/benchmark_results.txt`.
