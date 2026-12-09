yosys -import
read_verilog rtl/alt/fir_alu_pipe3.v
hierarchy -check -top fir_alu_pipe3
synth -top fir_alu_pipe3 -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib
opt_clean -purge
write_verilog -noattr syn/out/gate_pipe3.v
tee -o syn/out/area_pipe3.rpt stat -liberty syn/lib/Nangate45_typ.lib
