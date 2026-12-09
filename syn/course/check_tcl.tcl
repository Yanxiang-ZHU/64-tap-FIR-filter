#!/usr/bin/env tclsh
#=============================================================================
# check_tcl.tcl -- syntax check the DC and PT scripts without the tools
#
#   Every Synopsys command is stubbed out, then the script is sourced.  This
#   catches unbalanced braces, bad expr, missing variables and wrong argument
#   counts, which is exactly what wastes a 20-minute tool run on the server.
#   It does not check that the commands exist or that the design closes.
#
#   Run:  tclsh syn/course/check_tcl.tcl syn/course/alu_dc.tcl
#=============================================================================

set ::CALLS {}

proc stub {name} {
    uplevel #0 [list proc $name args [format {
        lappend ::CALLS %s
        if {[llength $args] > 0} {
            set last [lindex $args end]
            if {[string match "\{*" $last]} { uplevel 1 $last }
        }
        return ""
    } $name]]
}

foreach c {
    create_clock set_clock_uncertainty set_clock_transition set_input_delay
    set_output_delay set_load set_driving_cell set_false_path
    remove_from_collection all_inputs all_outputs get_ports get_clocks
    get_lib_cells current_design get_attribute get_timing_paths
    analyze elaborate link uniquify compile_ultra redirect write write_sdf
    write_sdc report_area report_qor report_timing report_power report_cell
    check_design read_verilog link_design read_sdc set_propagated_clock
    report_constraint report_clock_qor update_timing read_vcd update_power
    reset_switching_activity set_switching_activity propagate_switching_activity
    set_max_transition set_max_capacitance set_max_fanout set_max_area
    all_clocks current_instance get_cells get_nets get_pins report_net
    remove_clock
    set_input_transition set_case_analysis set_clock_gating_check
} { stub $c }

# get_attribute has to return a number for the expr calls that follow it
proc get_attribute {args} { return 0.10 }
proc get_timing_paths {args} { return "path" }

set argv [lrange $argv 0 end]
if {[llength $argv] < 1} {
    puts "usage: tclsh check_tcl.tcl <script.tcl> ..."
    exit 2
}

set bad 0
foreach f $argv {
    if {![file exists $f]} { puts "MISSING  $f"; incr bad; continue }
    set ch [open $f r]; set body [read $ch]; close $ch
    # a script that ends with `exit` would kill the checker; neutralise it
    regsub -all -line {^\s*exit\s*$} $body {} body
    if {![info complete $body]} {
        puts "INCOMPLETE  $f  (unbalanced braces or quotes)"
        incr bad
        continue
    }
    # eval the cleaned body, not `source $f`: sourcing re-reads the file from
    # disk and its trailing `exit` would terminate this checker
    set rc [catch {uplevel #0 $body} msg]
    if {$rc} {
        puts "ERROR    $f"
        puts "         $msg"
        incr bad
    } else {
        puts "OK       $f   ([llength $::CALLS] tool calls stubbed)"
        set ::CALLS {}
    }
}
exit [expr {$bad ? 1 : 0}]
