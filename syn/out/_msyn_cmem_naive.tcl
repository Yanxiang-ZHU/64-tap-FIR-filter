yosys -import
read_verilog rtl/alt3/fir_cmem_naive.v
hierarchy -check -top fir_cmem
synth -top fir_cmem -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib -constr syn/alu.constr
opt_clean -purge
write_verilog -noattr syn/out/gate_mem_cmem_naive.v
tee -o syn/out/area_mem_cmem_naive.rpt stat -liberty syn/lib/Nangate45_typ.lib
