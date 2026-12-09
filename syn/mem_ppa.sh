#!/bin/bash
# mem_ppa.sh -- post-synthesis PPA of the Report #3 memory blocks
#
#   Local open-source flow, the same one Report #2 was built on: yosys 0.52
#   elaborates and maps onto the Nangate45 standard cells, OpenSTA times the
#   gate netlist at the clk2 target of 1.25 ns (800 MHz).  The course tool flow
#   (Design Compiler / PrimeTime on the IBM 130 nm library) is in
#   report3/SERVER_RUNBOOK.md; this script is the local preview of it.
#
#   Configurations:
#     win_banked   rotating register-file window (rtl/fir_win.v)
#     win_naive    flat 64-deep shift register  (rtl/alt3/fir_win_naive.v)
#     cmem_banked  transposed coefficient memory (rtl/fir_cmem.v)
#     cmem_naive   flat 64-entry array           (rtl/alt3/fir_cmem_naive.v)
#     sync         dual-clock FIFO (rtl/fir_sync.v), two clock domains
#
#   Out:  syn/out/mem_ppa.csv   syn/out/gate_mem_<tag>.v   syn/out/*_mem_<tag>.rpt
#   Run:  bash syn/mem_ppa.sh        (from the project root, inside WSL)
set -u
cd "$(dirname "$0")/.." || exit 1
OUT=syn/out
LIB=syn/lib/Nangate45_typ.lib
mkdir -p $OUT

# ---- yosys: rtl -> gate netlist + area report --------------------------------
synth () {       # $1 tag  $2 rtl  $3 top
  cat > $OUT/_msyn_$1.tcl <<EOF
yosys -import
read_verilog $2
hierarchy -check -top $3
synth -top $3 -flatten
dfflibmap -liberty $LIB
abc -liberty $LIB -constr syn/alu.constr
opt_clean -purge
write_verilog -noattr $OUT/gate_mem_$1.v
tee -o $OUT/area_mem_$1.rpt stat -liberty $LIB
EOF
  yosys -q -c $OUT/_msyn_$1.tcl 2>/dev/null
}

# ---- OpenSTA: worst slack at 1.25 ns, single-clock block --------------------
sta_slack () {   # $1 tag  $2 period  $3 top  $4 input ports
  cat > $OUT/_msta_$1.tcl <<EOF
read_liberty $LIB
read_verilog $OUT/gate_mem_$1.v
link_design $3
create_clock -name clk -period $2 [get_ports clk]
set_clock_uncertainty 0.05 [get_clocks clk]
set_input_delay  0.10 -clock clk [get_ports {$4}]
set_output_delay 0.10 -clock clk [all_outputs]
set_load 0.005 [all_outputs]
# these blocks see high-fanout control nets -- we fans to ~1000 pins on the
# window -- and in the core those nets are buffer trees; driving them with a
# single BUF_X1 (right for the ALU's one-load-per-bit buses) models the
# unbuffered net instead of the core, so the inputs are driven by a strong
# buffer equivalent.  Design Compiler inserts these trees during compile.
set_driving_cell -lib_cell BUF_X16 [get_ports {$4}]
set_false_path -from [get_ports rstn]
report_worst_slack
EOF
  sta -no_splash -exit $OUT/_msta_$1.tcl 2>/dev/null | awk '/worst slack/{print $3}'
}

# ---- OpenSTA: dual-clock FIFO, both domains timed, sync crossings cut -------
sta_sync () {    # $1 tag  $2 period_r
  cat > $OUT/_msta_$1.tcl <<EOF
read_liberty $LIB
read_verilog $OUT/gate_mem_$1.v
link_design fir_sync
create_clock -name clk_w -period 10.0 [get_ports clk_w]
create_clock -name clk_r -period $2  [get_ports clk_r]
set_clock_uncertainty 0.05 [all_clocks]
# 2-FF pointer synchronisers make these the standard false paths
set_false_path -from [get_clocks clk_w] -to [get_clocks clk_r]
set_false_path -from [get_clocks clk_r] -to [get_clocks clk_w]
set_false_path -from [get_ports rstn]
set_input_delay  0.10 -clock clk_w [get_ports {we wdata}]
set_input_delay  0.10 -clock clk_r [get_ports {re}]
set_output_delay 0.10 -clock clk_r [get_ports {rdata empty full}]
set_load 0.005 [get_ports {rdata empty full}]
set_driving_cell -lib_cell BUF_X1 [get_ports {we wdata re}]
report_checks -path_delay max -group_count 2 -digits 4
EOF
  sta -no_splash -exit $OUT/_msta_$1.tcl 2>/dev/null | \
    awk '/Path Group:/{g=$3} /slack \(/{print g, $1}'
}

echo "variant,area_um2,cells,dffs,ws_at_target_ns,period_ns,fmax_mhz" > $OUT/mem_ppa.csv

run () {         # $1 tag  $2 rtl  $3 top  $4 input ports
  synth "$1" "$2" "$3"
  ws1=$(sta_slack "$1" 1.25 "$3" "$4")
  per=$(awk -v w="$ws1" 'BEGIN{printf "%.3f", 1.25 + (w<0?-w:0)}')
  ws2=$(sta_slack "$1" "$per" "$3" "$4")
  area=$(awk '/Chip area for module/{print $NF}' $OUT/area_mem_$1.rpt | tail -1)
  cells=$(awk '/Number of cells:/{print $NF}' $OUT/area_mem_$1.rpt | tail -1)
  dffs=$(awk '/DFF[A-Z]*_X[0-9] /{s+=$2} END{print s+0}' $OUT/area_mem_$1.rpt)
  fm=$(awk -v p="$per" 'BEGIN{printf "%.1f", 1000/p}')
  printf "%s,%s,%s,%s,%s,%s,%s\n" "$1" "$area" "$cells" "$dffs" "$ws1" "$per" "$fm" >> $OUT/mem_ppa.csv
  echo "$1  area=${area} um2  cells=$cells  dffs=$dffs  ws@1.25=$ws1  closes@${per}ns (${fm} MHz)  verify ws=$ws2"
}

run win_banked   rtl/fir_win.v                fir_win  "we din gidx"
run win_naive    rtl/alt3/fir_win_naive.v     fir_win  "we din gidx"
run cmem_banked  rtl/fir_cmem.v               fir_cmem "we waddr wdata gidx"
run cmem_naive   rtl/alt3/fir_cmem_naive.v    fir_cmem "we waddr wdata gidx"
run win_r        rtl/alt3/fir_win_r.v         fir_win_r  "we din gidx"
run cmem_r       rtl/alt3/fir_cmem_r.v        fir_cmem_r "we waddr wdata gidx"

# ---- dual-clock FIFO --------------------------------------------------------
synth sync rtl/fir_sync.v fir_sync
sw=$(sta_sync sync 1.25 | tee $OUT/sta_mem_sync.rpt)
ws_r=$(echo "$sw" | awk '/clk_r/{print $2}' | head -1)
ws_w=$(echo "$sw" | awk '/clk_w/{print $2}' | head -1)
per=$(awk -v w="$ws_r" 'BEGIN{printf "%.3f", 1.25 + (w<0?-w:0)}')
area=$(awk '/Chip area for module/{print $NF}' $OUT/area_mem_sync.rpt | tail -1)
cells=$(awk '/Number of cells:/{print $NF}' $OUT/area_mem_sync.rpt | tail -1)
dffs=$(awk '/DFF[A-Z]*_X[0-9] /{s+=$2} END{print s+0}' $OUT/area_mem_sync.rpt)
fm=$(awk -v p="$per" 'BEGIN{printf "%.1f", 1000/p}')
printf "sync,%s,%s,%s,%s,%s,%s\n" "$area" "$cells" "$dffs" "$ws_r" "$per" "$fm" >> $OUT/mem_ppa.csv
echo "sync  area=${area} um2  cells=$cells  dffs=$dffs  ws read@1.25=$ws_r  ws write@10ns=$ws_w  closes read@${per}ns (${fm} MHz)"
echo
cat $OUT/mem_ppa.csv
