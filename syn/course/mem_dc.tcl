#=============================================================================
# mem_dc.tcl -- Design Compiler synthesis of the Report #3 memory blocks
#
#   CSEE W4823 Advanced Logic Design -- FIR project, Report #3
#
#   Run from the project root on the course server:
#       dc_shell -f syn/course/mem_dc.tcl \
#            -x "set RTL_FILE rtl/fir_win.v; set TOP fir_win; set OUT_DIR out/win" \
#            2>&1 | tee out/win/dc.log
#
#   Every block is covered by changing RTL_FILE / TOP / OUT_DIR only:
#       rtl/fir_win.v              fir_win        (rotated bank window)
#       rtl/alt3/fir_win_naive.v   fir_win        (flat shift window)
#       rtl/alt3/fir_win_r.v       fir_win_r      (flat window, registered read)
#       rtl/fir_cmem.v             fir_cmem       (transposed CMEM)
#       rtl/alt3/fir_cmem_naive.v  fir_cmem       (flat CMEM)
#       rtl/alt3/fir_cmem_r.v      fir_cmem_r     (flat CMEM, registered read)
#       rtl/fir_sync.v             fir_sync       (dual-clock FIFO)
#
#   NOTE the module names: the alt3 naive variants reuse the module name of the
#   file they replace (drop-in replacements), so never compile two definitions
#   of one module in the same library run.
#
#   Outputs in $OUT_DIR:
#       <top>_nl.v   gate-level netlist (deliverable, item 3)
#       <top>.sdf    delay annotation
#       <top>.sdc    the constraints actually used
#       dc_area.rpt dc_timing.rpt dc_qor.rpt dc_power.rpt dc_check.rpt
#=============================================================================

#------------------------------------------------------------------------ EDIT
set LIB_DIR    "/courses/ee6321/share/ibm13rflpvt/synopsys"  ;# EDIT if needed
set TARGET_LIB "$LIB_DIR/scx3_cmos8rf_lpvt_tt_1p2v_25c.db"
set DRV_CELL   "BUF_X1"
set CLK_PERIOD 1.25                                ;# clk2 = 800 MHz

#------------------------------------------------------------- do not edit
if {![info exists RTL_FILE]} { set RTL_FILE "rtl/fir_win.v" }
if {![info exists TOP]}      { set TOP      "fir_win" }
if {![info exists OUT_DIR]}  { set OUT_DIR  "out/win" }

set search_path [list . $LIB_DIR [file dirname $RTL_FILE]]
set target_library $TARGET_LIB
set link_library   [concat "*" $TARGET_LIB]
set symbol_library ""

file mkdir $OUT_DIR

# parameters per top: the naive variants carry the same parameters as the
# files they replace; the _r variants keep them too.
switch -glob -- $TOP {
    fir_sync     { set PARAMS "DW=16, AW=3" }
    default      { set PARAMS "P=8, K=8" }
}

puts "=========================================================="
puts " RTL        : $RTL_FILE"
puts " top        : $TOP  ($PARAMS)"
puts " period     : $CLK_PERIOD ns"
puts " out dir    : $OUT_DIR"
puts "=========================================================="

analyze -format verilog -library WORK $RTL_FILE
elaborate $TOP -library WORK -parameters $PARAMS
current_design $TOP
link
uniquify

#---------------------------------------------------------------- constraints
# one clock at clk2 rate for the single-clock blocks; fir_sync gets both
# domains and the pointer synchroniser crossings are false paths.
if {$TOP eq "fir_sync"} {
    create_clock -name clk_w -period 10.0 [get_ports clk_w]
    create_clock -name clk_r -period $CLK_PERIOD [get_ports clk_r]
    set_clock_uncertainty 0.05 [all_clocks]
    set_input_delay  0.10 -clock clk_w [get_ports {we wdata}]
    set_input_delay  0.10 -clock clk_r [get_ports {re}]
    set_output_delay 0.10 -clock clk_r [get_ports {rdata empty full}]
    set_driving_cell -lib_cell $DRV_CELL [get_ports {we wdata re}]
    set_load 0.005 [get_ports {rdata empty full}]
    set_false_path -from [get_clocks clk_w] -to [get_clocks clk_r]
    set_false_path -from [get_clocks clk_r] -to [get_clocks clk_w]
    set_ideal_network [get_ports rstn]
} else {
    create_clock -name clk -period $CLK_PERIOD [get_ports clk]
    set_clock_uncertainty 0.05 [get_clocks clk]
    switch -glob -- $TOP {
        fir_cmem* { set INP {we waddr wdata gidx} }
        default   { set INP {we din gidx} }
    }
    set_input_delay  0.10 -clock clk [get_ports $INP]
    set_output_delay 0.10 -clock clk [all_outputs]
    set_driving_cell -lib_cell $DRV_CELL [get_ports $INP]
    set_load 0.005 [all_outputs]
    if {[sizeof_collection [get_ports rstn -quiet]] > 0} {
        set_ideal_network [get_ports rstn]
    }
}
# high-fanout control nets: keep the compiler from trading them away silently
set_max_fanout 32 [current_design]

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
write -format verilog -hierarchy -output $OUT_DIR/${TOP}_nl.v
write -format ddc     -hierarchy -output $OUT_DIR/${TOP}.ddc
write_sdf $OUT_DIR/${TOP}.sdf
write_sdc $OUT_DIR/${TOP}.sdc

puts "done: $OUT_DIR/${TOP}_nl.v"
exit
