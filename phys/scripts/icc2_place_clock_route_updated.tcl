
set COMMENTED_OUT [list ]

###################################################################
# This variable needs to be modified before running this script:
set DESIGN_NAME counter_cr
#set DESIGN_NAME stop_watch
# (run_lab10.sh sets it through the environment instead)
if {[info exists env(LAB10_DESIGN)]} { set DESIGN_NAME $env(LAB10_DESIGN) }

###################################################################
# Setup
puts "Hostnme : [info hostname]"

################################
# Directory housekeeping
foreach dir "outputs_pnr reports_pnr" {
  if {![file isdirectory $dir]} {
    file mkdir $dir
  }
}

redirect -file /dev/null {set start_time [clock seconds]}

#################################
set MW_TECH_FILE               /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/APR/N16ADFP_APR_ICC2/N16ADFP_APR_ICC2_11M.10a.tf 
set MAX_TLUPLUS_FILE           /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/RC/N16ADFP_STARRC/N16ADFP_STARRC_worst.nxtgrd 
set MIN_TLUPLUS_FILE           /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/RC/N16ADFP_STARRC/N16ADFP_STARRC_best.nxtgrd 
# set TLUPLUS_MAP_FILE            
set MW_POWER_NET                "VDD"
set MW_GROUND_NET               "VSS"


set no_row_gap 1
set_app_options -as_user_default -name time.remove_clock_reconvergence_pessimism -value true
set_host_options -max_cores 16
#### compressing data db/lib tosave space ####
set_app_options  -name  lib.setting.compress_design_lib -value true
################################
set elapsed_time [expr { ([clock seconds] - $start_time) / 60.0 }]
puts [format "##### Analyzing the Design. Runtime: %.2f mins #####" $elapsed_time]

##### Opening the lib and reading and linking the design ######
open_lib ${DESIGN_NAME}
#read_verilog -top full_chip_$DESIGN_NAME ./inputs/${DESIGN_NAME}_syn.vg
copy_block -from_block placement_done.design -to full_chip_${DESIGN_NAME}
current_block full_chip_${DESIGN_NAME}
link_block

#### Routing directions - must match the tech file: "ROUTING DIRECTION: VHV" ####
# (M1 vertical, M2 horizontal, ... alternating). The Lab 9 floorplan script sets
# them the other way round (its commented-out "M1 M3 M5 M7 M9" line is the right
# one). Harmless for Lab 9 placement, but with it every M4-M7 clock wire/via has an
# illegal width (ZRT-091 / ZRT-571), CTS cannot buffer (latency ~7 ns, skew ~4 ns)
# and routing ends with ~1500 DRCs.
set_attribute -objects [get_layers {M1 M3 M5 M7 M9 M11}] -name routing_direction -value vertical
set_attribute -objects [get_layers {M2 M4 M6 M8 M10}] -name routing_direction -value horizontal

#### Check the IO pads from Lab 9 (IO_pads.tcl fixed 2026-10-27) ####
# W/E pads must be rotated (R90/R270) so their pins face the core. The old
# IO_pads.tcl left them unrotated -> ~1000 route DRCs at the W pads.
set lab10_bad_pads {}
foreach_in_collection p [get_cells -quiet -filter "is_io==true && ref_name!~PCORNER*"] {
  if {[regexp {_[WE]_} [get_object_name $p]] && ![string match *90 [get_attribute $p orientation]] && ![string match *270 [get_attribute $p orientation]]} {
    lappend lab10_bad_pads [get_object_name $p]
  }
}
if {[llength $lab10_bad_pads]} {
  puts "LAB10 WARNING: [llength $lab10_bad_pads] W/E IO pads are not rotated (pins face the next pad, not the core)."
  puts "LAB10 WARNING: re-run Lab 9 with the corrected dp/scripts/IO_pads.tcl, or expect hundreds of route DRCs at the pads."
}

#### Keep the clock insertion delay at the 1 ns minimum (lab assignment) ####
# CCD (concurrent clock and data optimization, on by default in place_opt and
# clock_opt) may make clocks arrive EARLIER (prepone) or LATER (postpone) to fix
# timing. Preponing pulls the insertion delay below the 1 ns target (to ~0.85 ns
# here, to rescue the IO paths). Allow only postponing:
set_app_options -name ccd.max_prepone -value 0

### Defining the operating conditions ######
set_operating_conditions  -max tt0p8v25c -min tt0p8v25c 

#### Reading parasitic files #########
read_parasitic_tech -tlup $MAX_TLUPLUS_FILE -name tlu_max
read_parasitic_tech -tlup $MIN_TLUPLUS_FILE  -name tlu_min
set_parasitic_parameters -early_spec tlu_min -late_spec tlu_max

##### Some sanity checks and reporting ########
check_timing
report_clock -skew
report_clock
report_exceptions
report_disable_timing

#### Defining the the path groups ########
group_path -name inputs -from [all_inputs]
group_path -name output -to [all_outputs]
group_path -name comb -from [all_inputs] -to [all_outputs]
group_path -name reg2reg -from [all_registers -clock_pins] -to [all_registers -data_pins]

connect_pg_net -automatic
check_mv_design -pg_pin 

set_auto_disable_drc_nets -constant false -scan false -on_clock_network false
###############################
# Setting a false path on the SE, CGC bypass-pin (control point after latch)
# since it's a data-pin on the clock network and
# would typically be subjected false timing violations

# (N16: the clock-gating cell is CKLNQD*, its scan/test-enable pin is TE.
#  The SAED32 names CGLPPS*/SE match nothing -> SEL-005 error.)
set cg_te_pins [filter_collection [get_pins -quiet -of_objects \
                   [filter_collection [get_cells -hierarchical ] \
                                       "ref_name =~ CKLNQD*"]] "name == TE"]
if {[sizeof_collection $cg_te_pins] > 0} { set_false_path -to $cg_te_pins }
##### Check the below report for any exceptions #####
report_exceptions 

#### Defining the clock tree as ideal ###### 
set_ideal_network [all_fanout -flat -clock_tree]

##### Reading our def file from previous floorplan 
connect_pg_net -automatic
check_mv_design

### checking the physcial constraint before moving to plaement #####
check_physical_constraints


#### scan chain reordering app options ##### 
 
set_app_options -name opt.dft.optimize_scan_chain -value true
set_app_options -name opt.dft.clock_aware_scan_repartition_reorder -value true
set_app_options -name opt.dft.clock_aware_scan_reorder -value true


##### setting input transition and load ######
remove_driving_cell [remove_from_collection [all_inputs] [all_outputs]]
set_input_transition 0.2 [remove_from_collection [all_inputs] [all_outputs]]
# library cap unit is pF: 2.5 pF per output pad (2500 = 2.5 nF, the old SAED32 fF value)
set_load 2.5 [all_outputs]

#### Setting lvt voltage group and percentage of it #####
set_attribute [get_lib_cells N16ADFP_StdCelltt0p8v25c_ccs/*] threshold_voltage_group svt
set_attribute [get_lib_cells N16ADFP_StdCelltt0p8v25c_ccs/*LVT] threshold_voltage_group lvt
set_threshold_voltage_group_type -type low_vt lvt
set_multi_vth_constraint -low_vt_percentage 10 

#### App options for the place #######
set_app_options -name opt.common.user_instance_name_prefix -value "place"
set_app_options -name place_opt.flow.do_spg -value true
#### Low Power Placement (dynamic power) - manual step 13 ####
# set_optimize_pre_cts_power_options is an IC Compiler (1) command; ICC2 uses this app option
set_app_options -name place.coarse.low_power_placement -value true

check_mv_design

place_opt -from final_place

report_congestion > ./reports_pnr/${DESIGN_NAME}.congestion.rpt 
report_timing   > ./reports_pnr/${DESIGN_NAME}.timing_setup.rpt

#### setting clock attributes and routing rules #######
# Lab assignment: global skew < 0.2 ns and a MINIMUM insertion delay of 1 ns.
# -target_latency is the minimum insertion-delay target. Without it CTS adds
# no clock buffers at all for this design (one clock gate drives every flop).
# 1.15 ns, not 1.0: CTS sees pessimistic wire caps (the signal nets are not routed
# yet). After routing, stop_watch's tree (a chain of delay buffers ~170 um apart)
# measures ~12% faster: 1.05 at CTS -> 0.94 ns routed. 1.15 keeps it >= 1 ns.
set_clock_tree_options -target_skew 0.2 -target_latency 1.15 -clocks [all_clocks]
# NDR = double width + double spacing of the N16 defaults
# (M3 0.032 um, M4/M5 0.040 um; the old 0.112/0.336 values are SAED32 numbers)
create_routing_rule clock_routing_rule -widths {M3 0.064 M4 0.08 M5 0.08} -spacings {M3 0.064 M4 0.08 M5 0.08}
set_clock_routing_rules -min_routing_layer M3  -max_routing_layer M8  -rules clock_routing_rule  -clocks [all_clocks ]
# pF: 75 fF (75 = 75 pF, the old SAED32 fF value)
set_max_capacitance 0.075 -clock_path [all_clocks ]
set_max_transition 0.125 -clock_path [all_clocks ] 

##### Clock opt preparation ###### 
set CTS_CELLS_DEFAULT "CK*"
set_clock_tree_reference_subset -clocks [all_clocks ] -lib_cells [get_lib_cells $CTS_CELLS_DEFAULT]  
remove_clock_uncertainty [all_clocks]
remove_ideal_network [all_fanout -flat -clock_tree]
remove_ideal_network -all
set_app_options -name opt.common.user_instance_name_prefix -value "clock_opt"
set_app_options -name clock_opt.congestion.effort -value high 

clock_opt -from build_clock -to build_clock

update_clock_latency
optimize_dft -clock_aware

set DELAY_CELL_LIST "DEL*"
set_lib_cell_purpose -include hold [get_lib_cells "*/[join $DELAY_CELL_LIST { */}]"]
set_app_options -name clock_opt.flow.enable_global_route_opt -value false

clock_opt -from route_clock -to final_opto

mark_clock_tree -fix_sinks
set all_clock_nets  [get_nets -of [get_clock_tree_pins ]]
set_attribute -name physical_status -value locked -objects $all_clock_nets
########################################################
connect_pg_net -automatic 
update_clock_latency

#### clock timing reporting #######
report_timing -transition_time -capacitance
report_timing -delay_type min -transition_time -capacitance

#### post cts saving  block######## 
save_block  -as ${DESIGN_NAME}_post_cts

if {[file exists [glob -nocomplain cpd_pre_route_opt*]]} \
                        { sh rm -rf [glob -nocomplain cpd_pre_route_opt*] }

####### routing related app option setting ######## 
set_app_option -name route.common.net_max_layer_mode -value  hard
set_app_option -name route.common.net_min_layer_mode_soft_cost -value low
set_app_option -name route.common.global_max_layer_mode -value hard
set_app_option -name route.common.global_min_layer_mode -value allow_pin_connection
set_app_options -name route.common.tie_off_mode -value all
set_app_options -name route.common.post_detail_route_redundant_via_insertion -value medium 
set_app_options -name route.common.rc_driven_setup_effort_level -value  medium
set_app_options -name route.global.timing_driven -value  false
set_app_options -name route.track.timing_driven -value false
set_app_options -name route.detail.antenna -value false
set_app_options  -name route.detail.timing_driven -value true
set_app_options -name  route.detail.optimize_wire_via_effort_level -value medium 

################################
###### Tie cell insertion #################
set_lib_cell_purpose -include optimization  [get_lib_cell N16ADFP_StdCelltt0p8v25c_ccs/TIE* ]
set_attribute   [get_lib_cell N16ADFP_StdCelltt0p8v25c_ccs/TIE* ] -name dont_touch -value false
set eco_pins [get_flat_pins -filter "net_name == $MW_POWER_NET"]
set TIE_HIGH_CELL "TIEH*"
set TIE_LOW_CELL "TIEL*"
if {[sizeof_collection $eco_pins] > 0} {
	add_tie_cells -objects [get_pins $eco_pins] -tie_high_lib_cells [get_lib_cell $TIE_HIGH_CELL] -tie_low_lib_cells [get_lib_cell  $TIE_LOW_CELL]
}
##########################
### routing first iteration ########
route_auto -reuse_existing_global_route true -route_nondefault_nets_first true -max_detail_route_iterations 10
connect_pg_net -automatic

## ANTENNA is still in progress for Lab10 anoop004
####### Antenna fixing app options #####
#set ANTENNA_DIODE "ANTENNA_HVT" 
#set_app_options -name route.detail.diode_libcell_names -value "$ANTENNA_DIODE"
#set_app_options -name route.detail.antenna -value true
#set_app_options -name route.detail.default_gate_size -value 0
#set_app_options -name route.detail.hop_layers_to_fix_antenna -value true
#set_app_options -name route.detail.insert_diodes_during_routing -value true
#source /home/vlsilab/synopsys/SAED32_EDK/tech/milkyway/saed32nm_ant_1p9m.tcl
############# 

#### dont touch on the Tie cells #####
# (cells only: a dont_touch NET is "frozen" for the router - when legalize_placement
#  moves its tie cell the net can't be re-routed and stays open)
if { [sizeof_collection [get_cells -quiet -hier -filter "ref_name =~ $TIE_HIGH_CELL"]] } {
  set_dont_touch [get_cells -hier -filter "ref_name =~ $TIE_HIGH_CELL"]
}
### legalizing and incremental routing of tie cells #### 
legalize_placement -incremental
route_eco -open_net_driven true -reroute modified_nets_first_then_others
route_detail -incremental true 
#### spreading wires for physcial drc fixing #### 
spread_wires -timing_preserve_setup_slack_threshold 0.05 -timing_preserve_hold_slack_threshold 0.05 -pitch 0.5  -min_jog_length 2
widen_wires -timing_preserve_setup_slack_threshold 0.05  -timing_preserve_hold_slack_threshold 0.05

##### rout_opt one more routing optimization pass can be done if drc/timing is still an issue ####
# (moved before the fillers: fillers take every free site, so no optimization may follow them)
route_opt

####### DECAP and FILLER cells insertions (N16 cells) ###########
# decaps first (filler cells with metal), drop any that create routing DRCs,
# then plain fillers in every remaining site
create_stdcell_fillers -lib_cells [get_lib_cells "*/DCAP64BWP16P90 */DCAP32BWP16P90 */DCAP16BWP16P90 */DCAP8BWP16P90 */DCAP4BWP16P90"] -prefix DCAP
connect_pg_net -automatic
remove_stdcell_fillers_with_violation
create_stdcell_fillers -lib_cells [get_lib_cells "*/FILL64BWP16P90 */FILL32BWP16P90 */FILL16BWP16P90 */FILL8BWP16P90 */FILL4BWP16P90 */FILL3BWP16P90 */FILL2BWP16P90 */FILL1BWP16P90"] -prefix FILL
connect_pg_net -automatic
########### legality check should pass after filler insertion ##########
check_legality

route_detail -incremental true -max_number_iterations 10
# final routing check: DRCs, opens, antenna (should end with 0 violations / 0 open nets)
redirect -file ./reports_pnr/${DESIGN_NAME}.check_routes.rpt { check_routes }

##### metal fill (optional, not part of the assignment) - needs IC Validator and an N16 fill runset #####
#set_app_options -name signoff.create_metal_fill.runset -value "<N16 ICV metal-fill runset>"
#set_app_options  -name signoff.create_metal_fill.space_to_nets    -value {{M2 2x} {M3 2x} {M4 2x} {M5 2x}  {M6 2x}  {M7 2x}   {M8 2x}  {M9 2x}  {M10 2x}}
#signoff_create_metal_fill  -select_layers {M1 M2 M3 M4 M5 M6 M7 M8 M9}

#### reporting ##################
report_qor  >  ./reports_pnr/${DESIGN_NAME}.qor.rpt
# clock tree summary: repeaters, levels, max/min insertion delay (latency), global skew
redirect -file ./reports_pnr/${DESIGN_NAME}.clock.rpt {
  report_clock_qor -type summary
  report_clock_qor -type latency
  report_clock_timing -type skew
}
report_power >  ./reports_pnr/${DESIGN_NAME}.power.rpt
# setup / hold: worst path of each path group, plus the clock-gating check
set icg_en_pins [get_pins -quiet -of_objects [get_cells -quiet -hierarchical -filter "is_integrated_clock_gating_cell==true"] -filter "name == E"]
foreach {dtype rpt} {max timing_setup min timing_hold} {
  redirect -file ./reports_pnr/${DESIGN_NAME}.${rpt}.rpt {
    foreach grp {inputs output comb reg2reg} {
      puts "\n######## Path group: $grp   (-delay_type $dtype) ########"
      report_timing -groups $grp -delay_type $dtype -max_paths 1 -transition_time -capacitance -input_pins -nets -nosplit
    }
    puts "\n######## Clock-gating check: paths to the clock-gate enable pins   (-delay_type $dtype) ########"
    if {[sizeof_collection $icg_en_pins] > 0} {
      report_timing -to $icg_en_pins -delay_type $dtype -max_paths 1 -transition_time -capacitance -input_pins -nets -nosplit
    } else {
      puts "No clock-gating cells in this design."
    }
  }
}

####### output files generations #######
write_sdc -nosplit -output outputs_pnr/${DESIGN_NAME}.sdc
write_verilog -exclude {scalar_wire_declarations leaf_module_declarations pg_objects end_cap_cells well_tap_cells filler_cells pad_spacer_cells physical_only_cells cover_cells} -hierarchy all outputs_pnr/${DESIGN_NAME}.v
write_parasitics -hierarchical -compress -format spef -output outputs_pnr/${DESIGN_NAME}.spef
write_sdf outputs_pnr/${DESIGN_NAME}.sdf
# GDSII: N16 layer map, with the std-cell and IO-pad GDS merged in.
# -compress writes <design>.gds.gz (~90 MB; uncompressed the counter GDS is ~1 GB)
set N16_DIR /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals
set GDS_OUT_LAYER_MAP $N16_DIR/Tech/APR/N16ADFP_APR_ICC2/N16ADFP_APR_ICC2_Gdsout_11M.10a.map
set GDS_MERGE_FILES [list $N16_DIR/IP/stdcell/N16ADFP_StdCell/GDS/N16ADFP_StdCell.gds $N16_DIR/IP/stdio/N16ADFP_StdIO/GDS/N16ADFP_StdIO.gds]
write_gds -compress -layer_map $GDS_OUT_LAYER_MAP -layer_map_format icc2 -hierarchy all -fill include -output_pin geometry -long_names -lib_cell_view frame -merge_files $GDS_MERGE_FILES outputs_pnr/${DESIGN_NAME}.gds
write_saif  outputs_pnr/${DESIGN_NAME}.saif
#########################################
save_block -as final_routed_design

set elapsed_time [expr { ([clock seconds] - $start_time) / 60.0} ]
puts [format "##### Done. Runtime: %.2f mins, Memory Used: %.1f GB #####" $elapsed_time [expr [mem] / 1000000.0]]

