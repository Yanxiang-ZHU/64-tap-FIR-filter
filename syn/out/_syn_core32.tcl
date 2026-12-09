yosys -import
read_verilog report4/rtl/fir_core32.v report4/rtl/fir_alu_32mac.v              rtl/alt3/fir_win_r.v rtl/alt3/fir_cmem_r.v rtl/fir_sync.v
hierarchy -check -top fir_core32
synth -top fir_core32 -flatten
dfflibmap -liberty syn/lib/Nangate45_typ.lib
abc -liberty syn/lib/Nangate45_typ.lib -constr syn/alu.constr
insbuf -buf BUF_X4 A Z
opt_clean -purge
write_verilog -noattr syn/out/gate_core32.v
tee -o syn/out/area_core32.rpt stat -liberty syn/lib/Nangate45_typ.lib
