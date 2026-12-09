yosys -import
read_verilog rtl/fir_alu.v
hierarchy -check -top fir_alu
chparam -set PW 32 -set ACCW 32 fir_alu
synth -top fir_alu -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib
opt_clean -purge
write_verilog -noattr syn/out/gate_pw32_aw32.v
tee -o syn/out/area_pw32_aw32.rpt stat -liberty syn/lib/Nangate45_typ.lib
