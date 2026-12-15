# 64-Tap FIR Filter

A 64-tap FIR filter in Verilog, built for CSEE W4823 Advanced Logic Design.
16-bit Q1.15 samples and coefficients in, 16-bit Q7.9 results out, and it holds
100 MS/s: one sample every two clk2 cycles on a 200 MHz core clock.

Two complete cores live here. `fir_core` (P=8, K=8) is the baseline from
Report 1. `fir_core32` (P=32, K=2) is the finished design: a 32-lane 4-stage
multiply-accumulate array, a dual-clock FIFO on the sample side, and both
memories reading through registers so the schedule never stalls.

## What's in here

`rtl/` is synthesizable Verilog-2001.

| file | what it is |
|---|---|
| `fir_core32.v` | the finished core (P=32, K=2, registered memory reads) |
| `fir_core.v` | baseline core (P=8, K=8) |
| `fir_alu_32mac.v` | 32-lane 4-stage multiply-accumulate array |
| `fir_alu.v` | 2-stage P=8 array, the baseline compute block |
| `fir_win.v` | sample window, rotating banks (P=8 only) |
| `fir_cmem.v` | coefficient memory, transposed (P=8 only) |
| `fir_sync.v` | dual-clock FIFO, gray pointers |
| `alt/` | Report 2 pipeline-depth variants (`fir_alu_pipe3`, `fir_alu_pipe4`) |
| `alt3/` | Report 3 memory variants (flat layout, registered reads) |

The banked window and the transposed CMEM hard-code a mod-8 rotation, so they
only work at P=8. The flat variants in `alt3/` index `p + P*gidx` and
generalize, which is why `fir_core32` builds on `fir_win_r` and `fir_cmem_r`.

`tb/` holds the testbenches and the two reference models.

| file | what it checks |
|---|---|
| `tb_fir_core32.v` | the finished core end to end: directed cases, reset, preload, a random stream against an integer reference, and a throughput census |
| `tb_fir_core.v` | the baseline core against the float golden |
| `tb_fir_alu_32mac.v` | the 32-lane ALU: corners, reset, random stream |
| `tb_fir_alu_pipe.v` | the ALU pipeline variants, one bench, three depths |
| `tb_fir_sync.v` | FIFO fill/drain, ordered streaming, stall recovery |
| `fir_golden.v` | float reference model of the filter |
| `nrmse_golden.py` | independent golden: the fixed-point spec plus a binary32 multiply-accumulate, computes the NRMSE |

`results/` is the recorded measurements. `report/` is where the course reports
go. Simulation output lands in `sim/` and is not tracked.

## Results

| | |
|---|---|
| throughput | 100.0 MS/s sustained, 0 stalls, 0 starved slots (`results/core32_regression.log`) |
| fixed-point check | 4000/4000 outputs bit exact against the spec (`results/core32_nrmse.txt`) |
| NRMSE vs binary32 golden | 0.016950 % of the output range |
| max error | 0.5 LSB of Q7.9, 0 saturated outputs |
| memory area/power sweep | `results/mem_ppa.csv`, `results/mem_power.csv` |
| core synthesis preview | `results/core32_syn.log`, `results/core32_syn_buf.log` |

`REPRODUCIBILITY.md` lists every command behind these numbers.
