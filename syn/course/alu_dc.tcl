#=============================================================================
# alu_dc.tcl -- Design Compiler synthesis of the FIR ALU block
#
#   CSEE W4823 Advanced Logic Design -- FIR project, Report #2
#
#   Run:
#       dc_shell -f syn/course/alu_dc.tcl 2>&1 | tee out/dc.log
#
#   Change one thing at a time from the shell without editing this file:
#       dc_shell -f alu_dc.tcl -x "set RTL_FILE rtl/alt/fir_alu_pipe3.v; \
#                                  set TOP fir_alu_pipe3; \
#                                  set OUT_DIR out/p3"
#
#   Outputs go to $OUT_DIR:
#       fir_alu_nl.v   gate-level netlist     (deliverable for item 3)
#       fir_alu.sdf    delay annotation       (for back-annotated simulation)
#       fir_alu.sdc    the constraints actually used
#       dc_area.rpt    area
#       dc_timing.rpt  critical paths         (the number the report quotes)
#       dc_qor.rpt     summary
#       dc_power.rpt   compile-time power estimate, not the signoff number
#       dc_check.rpt   design rule check
#=============================================================================

#------------------------------------------------------------------------ EDIT
# Fill these in once for the course library.  Everything else is derived.
set LIB_DIR    "/path/to/course/lib"                  ;# EDIT
set TARGET_LIB "$LIB_DIR/your_library_tt.db"          ;# EDIT
set DRV_CELL   "BUF_X1"                               ;# EDIT, or set to ""
set CLK_PERIOD 1.25                                   ;# 800 MHz

#------------------------------------------------------------- do not edit
if {![info exists RTL_FILE]} { set RTL_FILE "rtl/fir_alu.v" }
if {![info exists TOP]}      { set TOP      "fir_alu" }
if {![info exists OUT_DIR]}  { set OUT_DIR  "out" }
if {![info exists PW]}       { set PW       20 }
if {![info exists ACCW]}     { set ACCW     32 }

set SDC "syn/course/fir_alu.sdc"
if {![file exists $SDC]} { set SDC "fir_alu.sdc" }

set search_path [list . $LIB_DIR [file dirname $RTL_FILE]]
set target_library $TARGET_LIB
set link_library   [concat "*" $TARGET_LIB]
set symbol_library ""

file mkdir $OUT_DIR

puts "=========================================================="
puts " RTL        : $RTL_FILE"
puts " top        : $TOP"
puts " parameters : P=8 PW=$PW ACCW=$ACCW"
puts " target lib : $TARGET_LIB"
puts " period     : $CLK_PERIOD ns"
puts " out dir    : $OUT_DIR"
puts "=========================================================="

#---------------------------------------------------------------------- read
# -format sverilog is a no-op for plain Verilog-2001 and avoids a fight if the
# file is ever saved with SV-compatible constructs.
analyze -format verilog -library WORK $RTL_FILE
elaborate $TOP -library WORK -parameters "P=8, PW=$PW, ACCW=$ACCW"
current_design $TOP
link
uniquify

#---------------------------------------------------------------- constraints
set DRV_CELL $DRV_CELL
source $SDC

#------------------------------------------------------------------- synthesis
compile_ultra

#---------------------------------------------------------------------- reports
redirect $OUT_DIR/dc_area.rpt   {report_area -hierarchy}
redirect $OUT_DIR/dc_qor.rpt    {report_qor}
redirect $OUT_DIR/dc_timing.rpt {report_timing -max_paths 10 -delay_type max \
                                 -input_pins -nets -transition_time \
                                 -capacitance}
redirect $OUT_DIR/dc_power.rpt  {report_power -analysis_effort high}
redirect $OUT_DIR/dc_cells.rpt  {report_cell}
redirect $OUT_DIR/dc_check.rpt  {check_design}

#-------------------------------------------------------------- netlist + SDF
write -format verilog -hierarchy -output $OUT_DIR/fir_alu_nl.v
write -format ddc     -hierarchy -output $OUT_DIR/fir_alu.ddc
write_sdf                                $OUT_DIR/fir_alu.sdf
write_sdc -nosplit                       $OUT_DIR/fir_alu.sdc

#--------------------------------------------------------------- quick verdict
# The verdict is printed for convenience; if an attribute is unsupported in
# this DC version the run must still finish with its reports written.
set wns  "n/a"
set area "n/a"
catch { set wns  [get_attribute [get_timing_paths -delay_type max -max_paths 1] slack] }
catch { set area [get_attribute [current_design] area] }

puts "=========================================================="
puts " RESULT  area = $area"
puts " RESULT  wns  = $wns ns   (positive means the clock closes)"
if {[string is double -strict $wns]} {
    puts " RESULT  fmax  ~ [format %.0f [expr {1000.0 / ($CLK_PERIOD - $wns)}]] MHz"
}
puts " If wns is n/a, read slack out of $OUT_DIR/dc_timing.rpt instead."
puts "=========================================================="
puts " Next:"
puts "   gate-level sim  : vcs -full64 -sverilog +v2k -y \$LIB_DIR +libext+.v \\"
puts "                     $OUT_DIR/fir_alu_nl.v tb/tb_fir_alu_pipe.v -o simv_gl"
puts "                     ./simv_gl +LAT=2"
puts "   timing + power  : pt_shell -f syn/course/alu_pt.tcl"
puts "=========================================================="
exit
