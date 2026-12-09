#!/bin/bash
#-----------------------------------------------------------------------------
# ppa_run.sh -- area and Fmax of the ALU pipeline variants
#
#   For each variant: synthesise onto Nangate45 with yosys, run OpenSTA at the
#   800 MHz target, then solve for the period at which the datapath closes.
#   With ideal clocks the arrival time does not depend on the period, so the
#   closing period is the target plus the magnitude of the reported slack; a
#   second STA run at that period confirms the result.
#
#   Out: syn/out/ppa.csv
#-----------------------------------------------------------------------------
set -u
cd "$(dirname "$0")/.." || exit 1
OUT=syn/out
LIB=syn/lib/Nangate45_typ.lib
mkdir -p $OUT

sta_slack () {   # $1 tag  $2 period  $3 top
  cat > $OUT/_sta_$1.tcl <<EOF
read_liberty $LIB
read_verilog $OUT/gate_$1.v
link_design $3
create_clock -name clk -period $2 [get_ports clk]
set_clock_uncertainty 0.05 [get_clocks clk]
set din [get_ports {start last xg cg}]
set_input_delay 0.10 -clock clk \$din
set_output_delay 0.10 -clock clk [all_outputs]
set_load 0.005 [all_outputs]
set_driving_cell -lib_cell BUF_X1 \$din
set_false_path -from [get_ports rstn]
report_worst_slack
EOF
  sta -no_splash -exit $OUT/_sta_$1.tcl 2>/dev/null | awk '/worst slack/{print $3}'
}

synth () {       # $1 tag  $2 rtl  $3 top
  cat > $OUT/_syn_$1.tcl <<EOF
yosys -import
read_verilog $2
hierarchy -check -top $3
synth -top $3 -flatten
dfflibmap -liberty $LIB
abc -liberty $LIB
opt_clean -purge
write_verilog -noattr $OUT/gate_$1.v
tee -o $OUT/area_$1.rpt stat -liberty $LIB
EOF
  yosys -q -c $OUT/_syn_$1.tcl 2>/dev/null
}

echo "variant,area_um2,cells,dffs,ws_at_1p25_ns,period_ns,fmax_mhz" > $OUT/ppa.csv

run () {         # $1 tag  $2 rtl  $3 top
  synth "$1" "$2" "$3"
  ws1=$(sta_slack "$1" 1.25 "$3")
  per=$(awk -v w="$ws1" 'BEGIN{printf "%.3f", 1.25 + (w<0?-w:0)}')
  ws2=$(sta_slack "$1" "$per" "$3")
  area=$(awk '/Chip area for module/{print $NF}' $OUT/area_$1.rpt | tail -1)
  cells=$(awk '/Number of cells:/{print $NF}' $OUT/area_$1.rpt | tail -1)
  dffs=$(awk '/DFF[A-Z]*_X[0-9] /{s+=$2} END{print s+0}' $OUT/area_$1.rpt)
  fm=$(awk -v p="$per" 'BEGIN{printf "%.1f", 1000/p}')
  printf "%s,%s,%s,%s,%s,%s,%s\n" "$1" "$area" "$cells" "$dffs" "$ws1" "$per" "$fm" >> $OUT/ppa.csv
  echo "$1  area=${area} um2  cells=$cells  dffs=$dffs  ws@1.25=$ws1  closes@${per}ns (${fm} MHz)  verify ws=$ws2"
}

run pipe2 rtl/fir_alu.v            fir_alu
run pipe3 rtl/alt/fir_alu_pipe3.v  fir_alu_pipe3
run pipe4 rtl/alt/fir_alu_pipe4.v  fir_alu_pipe4
