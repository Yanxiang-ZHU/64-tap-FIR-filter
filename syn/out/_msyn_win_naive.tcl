yosys -import
read_verilog rtl/alt3/fir_win_naive.v
hierarchy -check -top fir_win
synth -top fir_win -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib -constr syn/alu.constr
opt_clean -purge
write_verilog -noattr syn/out/gate_mem_win_naive.v
tee -o syn/out/area_mem_win_naive.rpt stat -liberty syn/lib/Nangate45_typ.lib
