##########################################################################
# Lab 9 steps 72-75: write the post-floorplan DEF that DC-Topo needs.
# Run from dp/ after the floorplan/placement flow:
#   icc2_shell -f scripts/write_def.tcl
# Design name: env LAB9_DESIGN (set by run_lab9.sh), else counter_cr.
# Does NOT save the block - cp_done keeps its cells.
##########################################################################
if {[info exists ::env(LAB9_DESIGN)]} {set DESIGN_NAME $::env(LAB9_DESIGN)} else {set DESIGN_NAME counter_cr}
open_lib $DESIGN_NAME
open_block cp_done
remove_cell [get_flat_cell * -filter "design_type==lib_cell"]
write_def -include {blockages specialnets vias cut_metal} -include_physical_status placed ./outputs/${DESIGN_NAME}.PostFloorplan.DEF
close_block -force
close_lib
exit
