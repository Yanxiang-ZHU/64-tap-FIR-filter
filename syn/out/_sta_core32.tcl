read_liberty syn/lib/Nangate45_typ.lib
read_verilog syn/out/gate_core32.v
link_design fir_core32
create_clock -name clk1 -period 10.0 [get_ports clk1]
create_clock -name clk2 -period 5.0  [get_ports clk2]
set_clock_uncertainty 0.05 [all_clocks]
set_false_path -from [get_clocks clk1] -to [get_clocks clk2]
set_false_path -from [get_clocks clk2] -to [get_clocks clk1]
set_input_delay  0.10 -clock clk1 [get_ports {din in_valid}]
set_input_delay  0.10 -clock clk2 [get_ports {cwe cwaddr cwdata}]
set_output_delay 0.10 -clock clk1 [get_ports {in_ready}]
set_output_delay 0.10 -clock clk2 [get_ports {y y_valid}]
set_load 0.005 [get_ports {in_ready y y_valid}]
set_driving_cell -lib_cell BUF_X16 [get_ports {din in_valid cwe cwaddr cwdata}]
set_false_path -from [get_ports rstn]
report_checks -path_delay max -group_count 4 -digits 3 -fields {slew cap}
report_worst_slack
