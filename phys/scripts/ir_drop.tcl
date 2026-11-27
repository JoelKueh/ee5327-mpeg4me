##########################################################################
# Lab 9 step 56: IR drop for ONE net (VDD or VSS).
# Run one net per icc2_shell session - both nets in one session runs out of
# memory on a 31 GB lab machine. Run from dp/:
#   icc2_shell -f scripts/ir_drop.tcl
# env LAB9_DESIGN (counter_cr | stop_watch) and LAB9_NET (VDD | VSS),
# set by run_lab9.sh; defaults counter_cr / VDD.
# Result: the "Maximum IR Drop for Net ..." line in the transcript.
##########################################################################
if {[info exists ::env(LAB9_DESIGN)]} {set DESIGN_NAME $::env(LAB9_DESIGN)} else {set DESIGN_NAME counter_cr}
if {[info exists ::env(LAB9_NET)]}    {set NET $::env(LAB9_NET)}            else {set NET VSS}
open_lib $DESIGN_NAME -read
open_block placement_done
# leave the M1/M2 rails out of the analysis (full grid = 13M+ resistors, out of memory)
set_app_options -name plan.pna.ignore_objects_below_layer -value M3
set PADS "VDD:PVDD1CDGM_H VDD:PVDD1CDGM_V VSS:PVDD1CDGM_H VSS:PVDD1CDGM_V"
if {$DESIGN_NAME eq "stop_watch"} {
  # assignment: 1.05 V core, 5 mW power budget, limit 105 mV
  analyze_power_plan -nets $NET -voltage 1.05 -power_budget 5 -pad_references $PADS
} else {
  # counter: 0.8 V core, power from the design
  analyze_power_plan -nets $NET -voltage 0.8 -analyze_power -pad_references $PADS
}
close_block -force
close_lib
exit
