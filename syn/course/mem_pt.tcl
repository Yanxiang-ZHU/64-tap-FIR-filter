#=============================================================================
# mem_pt.tcl -- PrimeTime timing and PrimeTime PX power for the Report #3 blocks
#
#   CSEE W4823 Advanced Logic Design -- FIR project, Report #3
#
#   Run after mem_dc.tcl, from the project root on the course server:
#       pt_shell -f syn/course/mem_pt.tcl \
#            -x "set OUT_DIR out/win; set TOP fir_win; \
#                set VCD sim/win_banked.vcd" \
#            2>&1 | tee out/win/pt.log
#
#   The VCD must come from a GATE-LEVEL simulation of THIS netlist (the run
#   that produced $OUT_DIR/<top>_nl.v).  An RTL VCD has different names and
#   PrimeTime will annotate nothing.  The unit testbenches dump one with the
#   +VCD plusarg; the file lands in sim/<testbench>.vcd.
#
#   Outputs in $OUT_DIR:
#       pt_timing.rpt   worst paths at the target clock
#       pt_slack.rpt    worst setup / hold slack summary
#       pt_power.rpt    total, switching, internal, leakage
#       pt_activity.rpt annotation coverage -- read it before quoting power
#=============================================================================

#------------------------------------------------------------------------ EDIT
set LIB_DIR    "/courses/ee6321/share/ibm13rflpvt/synopsys"   ;# EDIT if needed
set TARGET_LIB "$LIB_DIR/scx3_cmos8rf_lpvt_tt_1p2v_25c.db"
set CLK_PERIOD 1.25

#------------------------------------------------------------- do not edit
if {![info exists OUT_DIR]} { set OUT_DIR "out/win" }
if {![info exists TOP]}     { set TOP     "fir_win" }
if {![info exists VCD]}     { set VCD     "" }

set search_path [list . $LIB_DIR $OUT_DIR]
set target_library $TARGET_LIB
set link_library   [concat "*" $TARGET_LIB]

read_verilog $OUT_DIR/${TOP}_nl.v
current_design $TOP
link

#---------------------------------------------------------------- constraints
# the same constraints the netlist was synthesised with
source $OUT_DIR/${TOP}.sdc

#------------------------------------------------------------------ timing
redirect $OUT_DIR/pt_timing.rpt {report_timing -max_paths 10 -delay_type max \
                                 -input_pins -nets -transition_time \
                                 -capacitance}
redirect $OUT_DIR/pt_slack.rpt  {report_worst_slack}
redirect $OUT_DIR/pt_check.rpt  {check_timing -verbose}

#------------------------------------------------------------------- power
# switch off anything that is not switching in the VCD; report annotation
# coverage before quoting the number.
if {$VCD ne ""} {
    # the VCD is written by the unit testbench: its scope is the testbench top
    # with the DUT instance named dut.  The naive variants reuse the module
    # name of the block they replace, so tb_$TOP is right for every block.
    set TB "tb_$TOP"
    read_vcd $VCD -strip_path "$TB/dut"
    redirect $OUT_DIR/pt_activity.rpt {report_activity -list_unannotated}
    redirect $OUT_DIR/pt_power.rpt    {report_power -analysis_effort high}
} else {
    puts "NOTE: no VCD given (-x \"set VCD <file>\"), power skipped"
}

exit
