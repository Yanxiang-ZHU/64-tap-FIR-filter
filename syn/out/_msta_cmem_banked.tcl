read_liberty syn/lib/Nangate45_typ.lib
read_verilog syn/out/gate_mem_cmem_banked.v
link_design fir_cmem
create_clock -name clk -period 1.250 [get_ports clk]
set_clock_uncertainty 0.05 [get_clocks clk]
set_input_delay  0.10 -clock clk [get_ports {we waddr wdata gidx}]
set_output_delay 0.10 -clock clk [all_outputs]
set_load 0.005 [all_outputs]
# these blocks see high-fanout control nets -- we fans to ~1000 pins on the
# window -- and in the core those nets are buffer trees; driving them with a
# single BUF_X1 (right for the ALU's one-load-per-bit buses) models the
# unbuffered net instead of the core, so the inputs are driven by a strong
# buffer equivalent.  Design Compiler inserts these trees during compile.
set_driving_cell -lib_cell BUF_X16 [get_ports {we waddr wdata gidx}]
set_false_path -from [get_ports rstn]
report_worst_slack
