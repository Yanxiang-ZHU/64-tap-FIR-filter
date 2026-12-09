read_liberty syn/lib/Nangate45_typ.lib
read_verilog syn/out/gate_pipe3.v
link_design fir_alu_pipe3
create_clock -name clk -period 2.04 [get_ports clk]
set_clock_uncertainty 0.05 [get_clocks clk]
set din [get_ports {start last xg cg}]
set_input_delay 0.10 -clock clk $din
set_output_delay 0.10 -clock clk [all_outputs]
set_load 0.005 [all_outputs]
set_false_path -from [get_ports rstn]
report_checks -path_delay max -digits 3 > syn/out/p3_path.rpt
