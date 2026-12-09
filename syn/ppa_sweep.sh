#!/bin/bash
#-----------------------------------------------------------------------------
# ppa_sweep.sh -- area and Fmax of fir_alu over the design parameters
#
#   For each (PW, ACCW) point: synthesise with yosys onto Nangate45, then sweep
#   the STA period to find the smallest period that closes, i.e. Fmax.
#-----------------------------------------------------------------------------
set -u
cd "$(dirname "$0")/.." || exit 1
OUT=syn/out
LIB=syn/lib/Nangate45_typ.lib
mkdir -p $OUT

synth () {   # $1 PW  $2 ACCW  $3 tag
  cat > $OUT/_syn.tcl <<EOF
yosys -import
read_verilog rtl/fir_alu.v
hierarchy -check -top fir_alu
chparam -set PW $1 -set ACCW $2 fir_alu
synth -top fir_alu -flatten
dfflibmap -liberty $LIB
abc -liberty $LIB
opt_clean -purge
write_verilog -noattr $OUT/gate_$3.v
tee -o $OUT/area_$3.rpt stat -liberty $LIB
EOF
  yosys -q -c $OUT/_syn.tcl 2>/dev/null
}

fmax () {     # $1 tag -> echoes the smallest closing period in ns
  cat > $OUT/_sta.tcl <<EOF
read_liberty $LIB
read_verilog $OUT/gate_$1.v
link_design fir_alu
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
  sta -no_splash -exit $OUT/_sta.tcl 2>/dev/null | awk '/worst slack/{print $3}'
}

echo "PW ACCW area_um2 cells dffs ws_at_1.25"
for cfg in "16 32" "20 32" "20 26" "24 32" "32 32"; do
  set -- $cfg; PW=$1; ACCW=$2; tag="pw${PW}_aw${ACCW}"
  synth $PW $ACCW $tag
  area=$(awk '/Chip area for module/{print $NF}' $OUT/area_$tag.rpt | tail -1)
  cells=$(awk '/Number of cells:/{print $NF}' $OUT/area_$tag.rpt | tail -1)
  dffs=$(awk '/DFFR_X1 |DFF_X1 /{s+=$2} END{print s+0}' $OUT/area_$tag.rpt)
  ws=$(fmax $tag 1.25)
  echo "$PW $ACCW $area $cells $dffs $ws"
done
