yosys -import
read_verilog rtl/fir_cmem.v
hierarchy -check -top fir_cmem
synth -top fir_cmem -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib -constr syn/alu.constr
opt_clean -purge
write_verilog -noattr syn/out/gate_mem_cmem_banked.v
tee -o syn/out/area_mem_cmem_banked.rpt stat -liberty syn/lib/Nangate45_typ.lib
