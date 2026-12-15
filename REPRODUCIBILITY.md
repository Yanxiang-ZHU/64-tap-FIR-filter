# Implementation and Verification

## Finished core, throughput

```sh
iverilog -g2012 -o sim/core32.vvp -s tb_fir_core32 \
    tb/tb_fir_core32.v rtl/fir_core32.v rtl/fir_alu_32mac.v \
    rtl/alt3/fir_win_r.v rtl/alt3/fir_cmem_r.v rtl/fir_sync.v

vvp sim/core32.vvp +NS=2000 +SEED=18467
```

Expect `steady rate 100.0 MS/s`, `gaps>2 0`, `starved 0`, `RESULT: PASS`.
`+SEED` picks the stream, `+PHASE` shifts the clk2 edge in 0.1 ns steps (the
CDC hop), `+NS` is the length of the random stretch.

## Finished core, accuracy

```sh
vvp sim/core32.vvp +NS=4000 +SEED=7 +PHASE=0
python3 tb/nrmse_golden.py sim
```

Deterministic. The run writes `sim/core32_coef.csv` and `sim/core32_stream.csv`,
and the golden should report `4000/4000 bit exact` and `NRMSE (range)
0.016950 %`, the same numbers as `results/core32_nrmse.txt`. The golden
re-derives the fixed-point spec from the dumps and adds a sequential IEEE 754
binary32 multiply-accumulate; NRMSE is RMSE over the output range.

## Baseline core (P=8)

```sh
iverilog -g2012 -o sim/core.vvp -s tb_fir_core \
    rtl/fir_alu.v rtl/fir_cmem.v rtl/fir_win.v rtl/fir_sync.v rtl/fir_core.v \
    tb/fir_golden.v tb/tb_fir_core.v
vvp sim/core.vvp
vvp sim/core.vvp +SEED=1
```

Compared against the float golden, NRMSE stays under 0.006 % over 10000
outputs.

## FIFO

```sh
iverilog -g2012 -o sim/sync.vvp -s tb_fir_sync rtl/fir_sync.v tb/tb_fir_sync.v
vvp sim/sync.vvp
```

## ALUs

```sh
iverilog -g2012 -o sim/alu32.vvp -s tb_fir_alu_32mac \
    rtl/fir_alu_32mac.v tb/tb_fir_alu_32mac.v
vvp sim/alu32.vvp

iverilog -g2012 -Ptb_fir_alu_pipe.LAT=2 -o sim/pipe2.vvp -s tb_fir_alu_pipe \
    rtl/fir_alu.v tb/tb_fir_alu_pipe.v
vvp sim/pipe2.vvp
iverilog -g2012 -Ptb_fir_alu_pipe.LAT=3 -DUSE_PIPE3 -o sim/pipe3.vvp \
    -s tb_fir_alu_pipe rtl/alt/fir_alu_pipe3.v tb/tb_fir_alu_pipe.v
vvp sim/pipe3.vvp
iverilog -g2012 -Ptb_fir_alu_pipe.LAT=4 -Ptb_fir_alu_pipe.LAT_ACC=2 -DUSE_PIPE4 \
    -o sim/pipe4.vvp -s tb_fir_alu_pipe rtl/alt/fir_alu_pipe4.v tb/tb_fir_alu_pipe.v
vvp sim/pipe4.vvp
```

One bench covers the three pipeline depths; the defines pick the DUT.

## Where each results/ file came from

- `core32_regression.log` -- the throughput census run above, plus one
  `+PHASE=13` run to show the CDC hop does not move the rate.
- `core32_nrmse.txt` -- the golden model output for the `+NS=4000 +SEED=7` run.
- `mem_ppa.csv`, `mem_power.csv` -- area, timing and power sweep of the memory
  variants (Report 3), Yosys + OpenSTA + Nangate45 at 1.25 ns.
- `core32_syn.log`, `core32_syn_buf.log` -- synthesis preview of the full core,
  plain and with buffer insertion on the high-fanout control nets. The buffered
  run closes clk2 at 200 MHz with 2.75 ns to spare.
- `mem32_p32.log` -- recorded during development, kept as evidence for one
  design decision: at P=32 the banked window and the transposed CMEM fail their
  invariant (the mod-8 rotation does not generalize) while the flat variants
  pass. The bench that produced this was removed in the cleanup since the final
  core pins the memory choice; the core-level bench still exercises the two
  memories end to end.
