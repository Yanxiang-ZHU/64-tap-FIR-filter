yosys -import
read_verilog rtl/fir_alu.v
hierarchy -check -top fir_alu
synth -top fir_alu -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib
opt_clean -purge
write_verilog -noattr syn/out/gate_pipe2.v
tee -o syn/out/area_pipe2.rpt stat -liberty syn/lib/Nangate45_typ.lib
