#!/bin/bash
# mem_gl.sh -- gate-level verification and power preview of the Report #3 blocks
#
#   Each gate netlist produced by syn/mem_ppa.sh is simulated against its own
#   unit testbench (with the GATE define dropping the parameter overrides),
#   against behavioural cell models generated from the very liberty the netlist
#   was mapped onto.  A PASS here is the evidence that synthesis preserved the
#   logic, which a timing report cannot show.
#
#   Power: the same gate-level run dumps a VCD; scripts/power_est.py turns it
#   into a switched-capacitance estimate.  The testbench clocks run at 10 ns,
#   and one testbench cycle is one clk2 cycle of the real core, so the per-
#   cycle switched capacitance is scaled to 800 MHz below.  This is a lower
#   bound and a variant comparison basis, not signoff -- cell internal power
#   and wire capacitance are missing.  Server PrimeTime numbers supersede it.
#
#   Out:  syn/out/gl_mem_<tag>.log   syn/out/mem_power.csv
#   Run:  bash syn/mem_gl.sh         (from the project root, inside WSL)
set -u
cd "$(dirname "$0")/.." || exit 1
OUT=syn/out
LIB=syn/lib/Nangate45_typ.lib
SIM=syn/lib/cells_sim.v
VDD=1.1
mkdir -p $OUT sim

echo "variant,gl_result,sw_c_per_op_pF,p_800mhz_mW,workload" > $OUT/mem_power.csv

gl () {          # $1 tag  $2 tb  $3 netlist tag  $4 workload note
  iverilog -g2012 -DGATE -o sim/gl_$1.vvp -s $2 tb/$2.v $OUT/gate_mem_$3.v $SIM \
      2> $OUT/gl_$1.err
  if [ -s $OUT/gl_$1.err ]; then echo "$1 build warnings: $(head -1 $OUT/gl_$1.err)"; fi
  vvp sim/gl_$1.vvp +VCD > $OUT/gl_mem_$1.log 2>&1
  res=$(grep -oE 'RESULT: (PASS|FAIL.*)' $OUT/gl_mem_$1.log | head -1)
  # the VCD filename is fixed per testbench; move it aside per configuration
  src=sim/$2.vcd
  cp -f $src sim/${1}.vcd 2>/dev/null
  if [ ! -s sim/${1}.vcd ]; then
    printf "%s,%s,,, %s\n" "$1" "${res:-NO RESULT}" "$4" >> $OUT/mem_power.csv
    return
  fi
  pe=$(python3 scripts/power_est.py --vcd sim/${1}.vcd \
         --net $OUT/gate_mem_$3.v --lib $LIB --vdd $VDD 2>/dev/null)
  echo "$pe" > $OUT/pwr_mem_$1.txt
  # switched C * N01 (pF-events) and VCD window (ns) -> per-op switched C.
  # tb_fir_win / tb_fir_cmem: one op per 10 ns testbench cycle.
  # tb_fir_sync: clocks are real (clkr = 1.25 ns), one op per 1.25 ns.
  ev=$(echo "$pe" | awk -F: '/switched C \* N01/{gsub(/^ +/,"",$2); print $2}' | awk '{print $1}')
  win=$(echo "$pe" | awk -F: '/window/{gsub(/^ +/,"",$2); print $2}' | awk '{print $1}')
  cyc=10.0
  [ "$2" = tb_fir_sync ] && cyc=1.25
  n=$(awk -v w="$win" -v c="$cyc" 'BEGIN{printf "%.1f", w/c}')
  sw=$(awk -v e="$ev" -v n="$n" 'BEGIN{printf "%.3f", e/n}')
  p=$(awk -v s="$sw" 'BEGIN{printf "%.3f", s*1e-12*'"$VDD"'*'"$VDD"'*800e6*1e3}')
  printf "%s,%s,%s,%s,%s\n" "$1" "${res:-NO RESULT}" "$sw" "$p" "$4" >> $OUT/mem_power.csv
  echo "$1  ${res}  sw=${sw} pF/op  P@800MHz=${p} mW  ($4)"
}

gl win_banked   tb_fir_win  win_banked  "200 samples x 8 group reads"
gl win_naive    tb_fir_win  win_naive   "200 samples x 8 group reads"
gl cmem_banked  tb_fir_cmem cmem_banked "64 preload writes + read groups"
gl cmem_naive   tb_fir_cmem cmem_naive  "64 preload writes + read groups"
gl sync         tb_fir_sync sync        "streaming with random stalls"
gl win_r         tb_fir_win_r win_r      "200 samples x 8 group reads"
gl cmem_r        tb_fir_cmem_r cmem_r    "64 preload writes + read groups"

echo
cat $OUT/mem_power.csv
