#-----------------------------------------------------------------------------
# alu_syn.tcl -- yosys synthesis of fir_alu onto the Nangate45 standard cells
#
#   Read the RTL, elaborate, map to gates with ABC against the liberty, write
#   the gate-level netlist and the area/timing reports that the report quotes.
#
#   Run:  yosys -c syn/alu_syn.tcl        (from the project root)
#-----------------------------------------------------------------------------
yosys -import

set lib   syn/lib/Nangate45_typ.lib
set rtl   rtl/fir_alu.v
set out   syn/out

file mkdir $out

read_verilog -sv $rtl
hierarchy -check -top fir_alu
synth -top fir_alu -flatten

# map the generic gates onto real standard cells
dfflibmap -liberty $lib
abc      -liberty $lib -constr syn/alu.constr
opt_clean -purge

write_verilog -noattr $out/fir_alu_gate.v
write_json              $out/fir_alu_gate.json

# reports
tee -o $out/area.rpt  stat -liberty $lib
tee -o $out/stat.rpt  stat
