yosys -import
read_verilog rtl/fir_sync.v
hierarchy -check -top fir_sync
synth -top fir_sync -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib -constr syn/alu.constr
opt_clean -purge
write_verilog -noattr syn/out/gate_mem_sync.v
tee -o syn/out/area_mem_sync.rpt stat -liberty syn/lib/Nangate45_typ.lib
