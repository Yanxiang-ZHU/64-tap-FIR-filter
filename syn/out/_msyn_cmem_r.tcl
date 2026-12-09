yosys -import
read_verilog rtl/alt3/fir_cmem_r.v
hierarchy -check -top fir_cmem_r
synth -top fir_cmem_r -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib -constr syn/alu.constr
opt_clean -purge
write_verilog -noattr syn/out/gate_mem_cmem_r.v
tee -o syn/out/area_mem_cmem_r.rpt stat -liberty syn/lib/Nangate45_typ.lib
