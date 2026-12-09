read_liberty syn/lib/Nangate45_typ.lib
read_verilog syn/out/gate_mem_sync.v
link_design fir_sync
create_clock -name clk_w -period 10.0 [get_ports clk_w]
create_clock -name clk_r -period 1.25  [get_ports clk_r]
set_clock_uncertainty 0.05 [all_clocks]
# 2-FF pointer synchronisers make these the standard false paths
set_false_path -from [get_clocks clk_w] -to [get_clocks clk_r]
set_false_path -from [get_clocks clk_r] -to [get_clocks clk_w]
set_false_path -from [get_ports rstn]
set_input_delay  0.10 -clock clk_w [get_ports {we wdata}]
set_input_delay  0.10 -clock clk_r [get_ports {re}]
set_output_delay 0.10 -clock clk_r [get_ports {rdata empty full}]
set_load 0.005 [get_ports {rdata empty full}]
set_driving_cell -lib_cell BUF_X1 [get_ports {we wdata re}]
report_checks -path_delay max -group_count 2 -digits 4
