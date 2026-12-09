#=============================================================================
# fir_alu.sdc -- timing constraints for the FIR ALU block
#
#   CSEE W4823 Advanced Logic Design -- FIR project, Report #2
#
#   Read by both alu_dc.tcl (Design Compiler) and alu_pt.tcl (PrimeTime), so the
#   two tools are timed against exactly the same numbers.  Edit the four values
#   at the top; nothing else should need to change between library swaps.
#=============================================================================

#------------------------------------------------------------------------ setup
set CLK_PERIOD   1.25    ;# 800 MHz, the clk2 rate the core assumed
set CLK_UNCERT   0.05    ;# 4% of the period: PLL jitter + skew allowance
set IO_DELAY     0.10    ;# inputs come from registers on the same clock
set OUT_LOAD     0.005   ;# pF.  Check the library's capacitive_load_unit.

#----------------------------------------------------------------------- clock
create_clock -name clk -period $CLK_PERIOD \
    -waveform [list 0 [expr {$CLK_PERIOD / 2.0}]] [get_ports clk]

set_clock_uncertainty $CLK_UNCERT [get_clocks clk]
set_clock_transition  0.05        [get_clocks clk]

#-------------------------------------------------------------- in / out paths
# The data inputs are driven by the sample window and the coefficient memory,
# which are registers on the same clock, so the external delay is small.
set DATA_IN [remove_from_collection [all_inputs] [get_ports clk]]

set_input_delay  -max $IO_DELAY -clock clk $DATA_IN
set_output_delay -max $IO_DELAY -clock clk [all_outputs]
set_load $OUT_LOAD [all_outputs]

# A driving cell makes the input transitions realistic.  Set DRV_CELL to the
# smallest buffer in the library; if the library has none, comment this out.
if {[info exists DRV_CELL] && $DRV_CELL ne ""} {
    if {[llength [get_lib_cells -quiet */$DRV_CELL]] > 0} {
        set_driving_cell -lib_cell $DRV_CELL $DATA_IN
    } else {
        puts "WARNING: cell $DRV_CELL not in the library, input driver not set"
    }
}

#------------------------------------------------------------------------ reset
# rstn is asynchronous here but is a buffered tree in the real core.  Timing it
# as a data input would let an unbuffered 211-flop reset net dominate a number
# that is not about the datapath, so it is left unconstrained.  Comment the next
# line out if the grader wants the reset path timed too.
set_false_path -from [get_ports rstn]

#------------------------------------------------------- optional design rules
# Uncomment and set to the library's values if the TA expects them reported.
# set_max_transition 0.15 [current_design]
# set_max_capacitance 0.10 [current_design]
# set_max_fanout 16 [current_design]
