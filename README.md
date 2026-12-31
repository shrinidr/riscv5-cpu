# RV32I RISC-V CPU in SystemVerilog

A 32-bit RISC-V (RV32I) CPU built from scratch in SystemVerilog. It has a multi-cycle FSM datapath and an AXI4-Lite memory interface to Xilinx BRAM.

## Design

- **Datapath:** a multi-cycle FSM (`READY to FETCHING to EXEC`, plus load, store, and branch states, and `HALT` on `ebreak`).
- **Decoder and immediate generator:** handle R, I, U (`lui`), S, and B-type formats (26 instruction types).
- **ALU:** a custom unit (`alu_file.sv`) with error signaling for invalid operations.
- **Register file:** 32 × 32-bit (`reg_file.sv`)
- **Memory interface:** an AXI4-Lite manager over memory-mapped BRAM, which serves as unified instruction and data memory. It handles the following
  - independent AW/W handshakes
  - byte-lane write strobes for `sb`, `sh`, and `sw`
  - `lw`, sign-extended `lb` and `lh`, and zero-extended `lhu`
- **Branches:** `beq`, `bne`, `blt`, and `bge`.

## Simulation

The testbenches were run in the Vivado simulator (xsim). They expect a Xilinx **AXI BRAM Controller** IP instance named `axi_bram_ctrl_0`, connected to a Block Memory Generator BRAM (`tb_check.sv` uses `axi_bram_lab3`). Generate these IPs in Vivado, add the `rtl/` and `tb/` sources, and place the `.hex` program in the simulation working directory.

## Performance

These are the results for a bubble sort (376 instructions) in simulation at 100 MHz, compared with the open-source PicoRV32 core on the same AXI BRAM setup:

| Core | Cycles | CPI | Bus-busy cycles |
|------|--------|-----|-----------------|
| This CPU | 1,595 | ~4.2 | 1,012 (63%) |
| PicoRV32 | 2,139 | ~5.7 | 1,139 |

This CPU finishes the sort in about 25% fewer cycles than PicoRV32. The memory bus is busy 63% of the time, so memory access, and not compute, is the main bottleneck for the kind of program i tested with.

Full results are in `results/benchmark_results.txt`.
