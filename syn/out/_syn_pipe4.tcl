yosys -import
read_verilog rtl/alt/fir_alu_pipe4.v
hierarchy -check -top fir_alu_pipe4
synth -top fir_alu_pipe4 -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib
opt_clean -purge
write_verilog -noattr syn/out/gate_pipe4.v
tee -o syn/out/area_pipe4.rpt stat -liberty syn/lib/Nangate45_typ.lib
