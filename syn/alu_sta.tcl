#-----------------------------------------------------------------------------
# alu_sta.tcl -- OpenSTA static timing on the yosys/Nangate45 gate netlist
#
#   Target: clk2 = 800 MHz, i.e. a 1.25 ns period.  Inputs come from the window
#   and the coefficient memory, which are registers on the same clock, so they
#   get a modest input delay.  rstn is left ideal here: in the real core it is a
#   buffered tree, and an unbuffered 211-flop reset net would dominate a datapath
#   QoR number that is not about the datapath.
#
#   Run:  sta -no_splash -exit syn/alu_sta.tcl
#   Also: report_period.tcl style sweep over PERIOD to find Fmax.
#-----------------------------------------------------------------------------
set lib  syn/lib/Nangate45_typ.lib
set net  syn/out/fir_alu_gate.v
if {![info exists PERIOD]} { set PERIOD 1.25 }

read_liberty $lib
read_verilog $net
link_design fir_alu

create_clock -name clk -period $PERIOD [get_ports clk]
set_clock_uncertainty 0.05 [get_clocks clk]

set din [get_ports {start last xg cg}]
set_input_delay  0.10 -clock clk $din
set_output_delay 0.10 -clock clk [all_outputs]
set_load 0.005 [all_outputs]
set_driving_cell -lib_cell BUF_X1 $din
set_false_path -from [get_ports rstn]

report_checks -path_delay max -group_count 3 -digits 3 -fields {slew cap fanout} > syn/out/sta_path.rpt
report_checks -path_group clk -path_delay max -digits 3 -fields {slew cap fanout} > syn/out/sta_datapath.rpt
report_worst_slack > syn/out/sta_ws.rpt
report_tns >> syn/out/sta_ws.rpt
puts "PERIOD $PERIOD"
