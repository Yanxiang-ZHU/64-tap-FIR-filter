#=============================================================================
# alu_pt.tcl -- PrimeTime timing and PrimeTime PX power for the FIR ALU
#
#   CSEE W4823 Advanced Logic Design -- FIR project, Report #2
#
#   Run after alu_dc.tcl:
#       pt_shell -f syn/course/alu_pt.tcl 2>&1 | tee out/pt.log
#
#   Optional overrides:
#       pt_shell -f alu_pt.tcl -x "set OUT_DIR out/p3; set TOP fir_alu_pipe3"
#
#   The VCD must come from a GATE-LEVEL simulation of this same netlist.  Names
#   in an RTL VCD do not match the netlist and PT will silently find no
#   activity.  Use the band-limited run (+REAL): white noise toggles almost
#   every node every cycle and overstates dynamic power by a large factor.
#=============================================================================

#------------------------------------------------------------------------ EDIT
set LIB_DIR    "/path/to/course/lib"                 ;# EDIT
set TARGET_LIB "$LIB_DIR/your_library_tt.db"         ;# EDIT

#------------------------------------------------------------- do not edit
if {![info exists OUT_DIR]} { set OUT_DIR "out" }
if {![info exists TOP]}     { set TOP     "fir_alu" }
if {![info exists VCD]}     { set VCD     "$OUT_DIR/vcd_real.vcd" }
if {![info exists VCD_NOISE]} { set VCD_NOISE "$OUT_DIR/vcd_noise.vcd" }

set NETLIST "$OUT_DIR/fir_alu_nl.v"
set SDC     "$OUT_DIR/fir_alu.sdc"
set CLK_PERIOD 1.25

set search_path  [list . $LIB_DIR $OUT_DIR]
set link_library [concat "*" $TARGET_LIB]
set target_library $TARGET_LIB

#------------------------------------------------------------------- read in
read_verilog $NETLIST
current_design $TOP
link_design
if {[file exists $SDC]} {
    read_sdc $SDC
} else {
    puts "WARNING: $SDC not found, timing against an unconstrained design"
}
set_propagated_clock [all_clocks]

#----------------------------------------------------------- (a) timing at 800M
puts "\n=== timing at the 800 MHz target ==="
redirect $OUT_DIR/pt_timing.rpt {
    report_timing -delay_type max -max_paths 20 -nets -transition_time \
                  -capacitance -input_pins
}
redirect $OUT_DIR/pt_violators.rpt  {report_constraint -all_violators}
redirect $OUT_DIR/pt_clock.rpt      {report_clock_qor}
redirect $OUT_DIR/pt_area.rpt       {report_area -hierarchy}

#--------------------------------------------- (b) find the closing period
# The arrival time does not depend on the period when the clock is ideal, so
# one pass tells us where the design closes.  The bisection below confirms it.
set lo 0.40
set hi 4.00
set closing $hi
for {set i 0} {$i < 12} {incr i} {
    set mid [expr {($lo + $hi) / 2.0}]
    # a clock of the same name already exists; replace it, do not stack
    if {[llength [get_clocks -quiet clk]] > 0} { remove_clock clk }
    create_clock -name clk -period $mid [get_ports clk]
    set_propagated_clock [all_clocks]
    update_timing -full
    set wns [get_attribute [get_timing_paths -delay_type max -max_paths 1] slack]
    if {$wns >= 0.0} { set hi $mid ; set closing $mid } else { set lo $mid }
}
set fmax [expr {1000.0 / $closing}]
puts "\n=== closing period $closing ns  =>  fmax $fmax MHz ==="
set fh [open $OUT_DIR/pt_fmax.txt w]
puts $fh "closing_period_ns $closing"
puts $fh "fmax_mhz [format %.1f $fmax]"
close $fh

# restore the nominal clock for the remaining reports
if {[llength [get_clocks -quiet clk]] > 0} { remove_clock clk }
create_clock -name clk -period $CLK_PERIOD [get_ports clk]
set_propagated_clock [all_clocks]

#------------------------------------------------ (c) power with real activity
if {[file exists $VCD]} {
    puts "\n=== power with VCD activity: $VCD ==="
    read_vcd $VCD -strip_path tb_fir_alu_pipe/dut
    update_power
    redirect $OUT_DIR/pt_power_vcd.rpt  {report_power -verbose}
    redirect $OUT_DIR/pt_power_hier.rpt {report_power -verbose -hierarchy}
} else {
    puts "WARNING: $VCD not found, skipping the VCD-annotated power run"
}

# run the noise VCD too, as an upper bound, if it is there
if {[file exists $VCD_NOISE]} {
    puts "\n=== power with white-noise activity (upper bound) ==="
    reset_switching_activity
    read_vcd $VCD_NOISE -strip_path tb_fir_alu_pipe/dut
    update_power
    redirect $OUT_DIR/pt_power_noise.rpt {report_power -verbose}
}

#----------------------------------------- (d) power at a nominal toggle rate
# This is what the tool would report without a VCD.  Comparing (c) and (d) is
# the point of item 4 of the assignment.
puts "\n=== power at a nominal toggle rate ==="
reset_switching_activity
set_switching_activity -static_probability 0.5 -toggle_rate 0.2 [all_inputs]
propagate_switching_activity
update_power
redirect $OUT_DIR/pt_power_flat.rpt {report_power -verbose}

puts "\n=========================================================="
puts " PrimeTime finished. Send back:"
puts "   $OUT_DIR/pt_timing.rpt"
puts "   $OUT_DIR/pt_power_vcd.rpt"
puts "   $OUT_DIR/pt_fmax.txt"
puts "   $OUT_DIR/pt_violators.rpt"
puts "=========================================================="
exit
