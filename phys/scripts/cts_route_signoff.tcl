set COMMENTED_OUT [list ]

###################################################################
# Pull from Makefile environment (with defaults for interactive runs)
###################################################################
set DESIGN_NAME [expr {[info exists ::env(DESIGN_NAME)] ? $::env(DESIGN_NAME) : "h264_FINAL"}]
set TOP_MODULE  [expr {[info exists ::env(TOP_MODULE)]  ? $::env(TOP_MODULE)  : "me_top"}]

set IN_DIR      ./inputs/${DESIGN_NAME}
set OUT_DIR     ./outputs_pnr/${DESIGN_NAME}
set REPORT_DIR  ./reports_pnr/${DESIGN_NAME}
set LOG_DIR     ./logs/${DESIGN_NAME}

puts "Hostname : [info hostname]"
puts "Design   : ${DESIGN_NAME} (Top: ${TOP_MODULE})"

# Directory housekeeping
foreach dir [list $OUT_DIR $REPORT_DIR $LOG_DIR] {
    if {![file isdirectory $dir]} {
        file mkdir $dir
    }
}
redirect -file /dev/null {set start_time [clock seconds]}

#################################
# Tech & Parasitic Files (N16)
#################################
set MW_TECH_FILE     /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/APR/N16ADFP_APR_ICC2/N16ADFP_APR_ICC2_11M.10a.tf
set MAX_TLUPLUS_FILE /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/RC/N16ADFP_STARRC/N16ADFP_STARRC_worst.nxtgrd
set MIN_TLUPLUS_FILE /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/RC/N16ADFP_STARRC/N16ADFP_STARRC_best.nxtgrd
set MW_POWER_NET     "VDD"
set MW_GROUND_NET    "VSS"

set no_row_gap 1
set_app_options -as_user_default -name time.remove_clock_reconvergence_pessimism -value true
set_host_options -max_cores 16
set_app_options -name lib.setting.compress_design_lib -value true

##### Open lib and copy placement_done block #####
open_lib ${DESIGN_NAME}
copy_block -from_block placement_done.design -to ${TOP_MODULE}_pnr -force
current_block ${TOP_MODULE}_pnr
link_block

#### Routing directions (N16 VHV) ####
set_attribute -objects [get_layers {M1 M3 M5 M7 M9 M11}] -name routing_direction -value vertical
set_attribute -objects [get_layers {M2 M4 M6 M8 M10}]    -name routing_direction -value horizontal

### Operating conditions & parasitics ###
set_operating_conditions \
    -max tt0p8v25c -max_library N16ADFP_StdCelltt0p8v25c_ccs \
    -min tt0p8v25c -min_library N16ADFP_StdCelltt0p8v25c_ccs
read_parasitic_tech -tlup $MAX_TLUPLUS_FILE -name tlu_max
read_parasitic_tech -tlup $MIN_TLUPLUS_FILE -name tlu_min
set_parasitic_parameters -early_spec tlu_min -late_spec tlu_max

### Optional: Read SAIF for accurate post-route power ###
if {[file exists ${IN_DIR}/${DESIGN_NAME}_scaled.saif]} {
    read_saif ${IN_DIR}/${DESIGN_NAME}_scaled.saif -strip_path me_top_saif_tb/dut
} else {
    puts "==>FATAL: ${IN_DIR}/${DESIGN_NAME}_scaled.saif does not exist. Exiting..."
    exit 1
}

##### Sanity checks #####
check_timing
report_clock -skew
report_clock
report_exceptions
report_disable_timing

#### Path groups ####
group_path -name inputs  -from [all_inputs]
group_path -name output  -to [all_outputs]
group_path -name comb    -from [all_inputs] -to [all_outputs]
group_path -name reg2reg -from [all_registers -clock_pins] -to [all_registers -data_pins]

connect_pg_net -automatic
check_mv_design -pg_pin

set_auto_disable_drc_nets -constant false -scan false -on_clock_network false

# False path on N16 clock-gating TE pins
set cg_te_pins [filter_collection [get_pins -quiet -of_objects \
                   [filter_collection [get_cells -hierarchical] \
                                       "ref_name =~ CKLNQD*"]] "name == TE"]
if {[sizeof_collection $cg_te_pins] > 0} { set_false_path -to $cg_te_pins }
report_exceptions

#### Ideal clock before CTS ####
set_ideal_network [all_fanout -flat -clock_tree]

connect_pg_net -automatic
check_mv_design
check_physical_constraints

#### Scan chain reordering app options (used if SCANDEF was loaded) ####
set_app_options -name opt.dft.optimize_scan_chain -value true
set_app_options -name opt.dft.clock_aware_scan_repartition_reorder -value true
set_app_options -name opt.dft.clock_aware_scan_reorder -value true

##### Block-level input transition and output load #####
remove_driving_cell [remove_from_collection [all_inputs] [all_outputs]]
set_input_transition 0.05 [remove_from_collection [all_inputs] [all_outputs]]
set_load 0.03 [all_outputs]

#### LVT voltage group constraint (10% max LVT) ####
set_attribute [get_lib_cells N16ADFP_StdCelltt0p8v25c_ccs/*]    threshold_voltage_group svt
set_attribute [get_lib_cells N16ADFP_StdCelltt0p8v25c_ccs/*LVT] threshold_voltage_group lvt
set_threshold_voltage_group_type -type low_vt lvt
set_multi_vth_constraint -low_vt_percentage 10

#### Final placement refinement ####
set_app_options -name opt.common.user_instance_name_prefix -value "place"
set_app_options -name place_opt.flow.do_spg                -value true
set_app_options -name place.coarse.low_power_placement     -value true

check_mv_design
place_opt -from final_place

report_congestion > ${REPORT_DIR}/${DESIGN_NAME}.congestion.rpt
report_timing     > ${REPORT_DIR}/${DESIGN_NAME}.timing_setup_pre_cts.rpt

#### Clock tree options & NDRs (800 MHz target, no artificial min latency) ####
set_clock_tree_options -target_skew 0.15 -clocks [all_clocks]
create_routing_rule clock_routing_rule -widths {M3 0.064 M4 0.08 M5 0.08} -spacings {M3 0.064 M4 0.08 M5 0.08}
set_clock_routing_rules -min_routing_layer M3 -max_routing_layer M8 -rules clock_routing_rule -clocks [all_clocks]
set_max_capacitance 0.075 -clock_path [all_clocks]
set_max_transition  0.125 -clock_path [all_clocks]

##### Clock opt #####
set CTS_CELLS_DEFAULT "CK*"
set_clock_tree_reference_subset -clocks [all_clocks] -lib_cells [get_lib_cells $CTS_CELLS_DEFAULT]
remove_clock_uncertainty [all_clocks]
set_clock_uncertainty -setup 0.08 [get_clocks clk]
set_clock_uncertainty -hold  0.02 [get_clocks clk]
remove_ideal_network [all_fanout -flat -clock_tree]
remove_ideal_network -all
set_app_options -name opt.common.user_instance_name_prefix -value "clock_opt"
set_app_options -name clock_opt.congestion.effort          -value high

### Match PrimeTime signoff OCV derates during CTS & route_opt ###
set_timing_derate -cell_delay -early 0.90
set_timing_derate -cell_delay -late  1.05
set_timing_derate -net_delay  -early 0.95
set_timing_derate -net_delay  -late  1.10

### Enable hold fixing during route_opt ###
set_app_options -name route_opt.flow.enable_ccd -value true
set_app_options -name opt.common.max_fanout     -value 32

clock_opt -from build_clock -to build_clock

update_clock_latency
optimize_dft -clock_aware

set DELAY_CELL_LIST "DEL*"
set_lib_cell_purpose -include hold [get_lib_cells "*/[join $DELAY_CELL_LIST { */}]"]
set_app_options -name clock_opt.flow.enable_global_route_opt -value false

clock_opt -from route_clock -to final_opto

mark_clock_tree -fix_sinks
set all_clock_nets [get_nets -of [get_clock_tree_pins]]
set_attribute -name physical_status -value locked -objects $all_clock_nets

connect_pg_net -automatic
update_clock_latency

report_timing -transition_time -capacitance
report_timing -delay_type min -transition_time -capacitance

save_block -as ${DESIGN_NAME}_post_cts

if {[file exists [glob -nocomplain cpd_pre_route_opt*]]} {
    sh rm -rf [glob -nocomplain cpd_pre_route_opt*]
}

####### Routing app options ########
set_app_options -name route.common.net_max_layer_mode -value hard
set_app_options -name route.common.net_min_layer_mode_soft_cost -value low
set_app_options -name route.common.global_max_layer_mode -value hard
set_app_options -name route.common.global_min_layer_mode -value allow_pin_connection
set_app_options -name route.common.tie_off_mode -value all
set_app_options -name route.common.post_detail_route_redundant_via_insertion -value medium
set_app_options -name route.common.rc_driven_setup_effort_level -value medium
set_app_options -name route.global.timing_driven -value false
set_app_options -name route.track.timing_driven  -value false
set_app_options -name route.detail.antenna       -value false
set_app_options -name route.detail.timing_driven -value true
set_app_options -name route.detail.optimize_wire_via_effort_level -value medium

###### Tie cell insertion ######
set_lib_cell_purpose -include optimization [get_lib_cell N16ADFP_StdCelltt0p8v25c_ccs/TIE*]
set_attribute [get_lib_cell N16ADFP_StdCelltt0p8v25c_ccs/TIE*] -name dont_touch -value false
set eco_pins [get_flat_pins -quiet -filter "net_name == $MW_POWER_NET"]
set TIE_HIGH_CELL "TIEH*"
set TIE_LOW_CELL  "TIEL*"
if {[sizeof_collection $eco_pins] > 0} {
    add_tie_cells -objects $eco_pins \
        -tie_high_lib_cells [get_lib_cell $TIE_HIGH_CELL] \
        -tie_low_lib_cells  [get_lib_cell $TIE_LOW_CELL]
}

### Routing ###
route_auto -reuse_existing_global_route true -route_nondefault_nets_first true -max_detail_route_iterations 10
connect_pg_net -automatic

if {[sizeof_collection [get_cells -quiet -hier -filter "ref_name =~ $TIE_HIGH_CELL"]] > 0} {
    set_dont_touch [get_cells -hier -filter "ref_name =~ $TIE_HIGH_CELL"]
}

legalize_placement -incremental
route_eco -open_net_driven true -reroute modified_nets_first_then_others
route_detail -incremental true

spread_wires -timing_preserve_setup_slack_threshold 0.05 -timing_preserve_hold_slack_threshold 0.05 -pitch 0.5 -min_jog_length 2
widen_wires  -timing_preserve_setup_slack_threshold 0.05 -timing_preserve_hold_slack_threshold 0.05

route_opt

####### DECAP and FILLER insertion (N16) #######
create_stdcell_fillers -lib_cells [get_lib_cells "*/DCAP64BWP16P90 */DCAP32BWP16P90 */DCAP16BWP16P90 */DCAP8BWP16P90 */DCAP4BWP16P90"] -prefix DCAP
connect_pg_net -automatic
remove_stdcell_fillers_with_violation
create_stdcell_fillers -lib_cells [get_lib_cells "*/FILL64BWP16P90 */FILL32BWP16P90 */FILL16BWP16P90 */FILL8BWP16P90 */FILL4BWP16P90 */FILL3BWP16P90 */FILL2BWP16P90 */FILL1BWP16P90"] -prefix FILL
connect_pg_net -automatic

check_legality
route_detail -incremental true -max_number_iterations 10
redirect -file ${REPORT_DIR}/${DESIGN_NAME}.check_routes.rpt { check_routes }

### Remove optimization derates & restore real signoff uncertainty before reporting/write_sdc ###
reset_timing_derate
remove_clock_uncertainty [all_clocks]
set_clock_uncertainty -setup 0.05 [get_clocks clk]

#### Final Reporting (includes report_design & report_area for Report II) ####
report_design       > ${REPORT_DIR}/${DESIGN_NAME}.design.rpt
report_utilization  > ${REPORT_DIR}/${DESIGN_NAME}.area.rpt
report_qor          > ${REPORT_DIR}/${DESIGN_NAME}.qor.rpt
report_power        > ${REPORT_DIR}/${DESIGN_NAME}.power.rpt

redirect -file ${REPORT_DIR}/${DESIGN_NAME}.clock.rpt {
    report_clock_qor -type summary
    report_clock_qor -type latency
    report_clock_timing -type skew
}

set icg_en_pins [get_pins -quiet -of_objects [get_cells -quiet -hierarchical -filter "is_integrated_clock_gating_cell==true"] -filter "name == E"]
foreach {dtype rpt} {max timing_setup min timing_hold} {
    redirect -file ${REPORT_DIR}/${DESIGN_NAME}.${rpt}.rpt {
        foreach grp {inputs output comb reg2reg} {
            puts "\n######## Path group: $grp   (-delay_type $dtype) ########"
            report_timing -groups $grp -delay_type $dtype -max_paths 1 -transition_time -capacitance -input_pins -nets -nosplit
        }
        puts "\n######## Clock-gating check: paths to clock-gate enable pins (-delay_type $dtype) ########"
        if {[sizeof_collection $icg_en_pins] > 0} {
            report_timing -to $icg_en_pins -delay_type $dtype -max_paths 1 -transition_time -capacitance -input_pins -nets -nosplit
        } else {
            puts "No clock-gating cells in this design."
        }
    }
}

####### Sign-off Output Files #######
set_clock_uncertainty -setup 0.05 [get_clocks clk]
write_sdc -nosplit -output ${OUT_DIR}/${DESIGN_NAME}.sdc
write_verilog -exclude {scalar_wire_declarations leaf_module_declarations pg_objects end_cap_cells well_tap_cells filler_cells pad_spacer_cells physical_only_cells cover_cells} -hierarchy all ${OUT_DIR}/${DESIGN_NAME}.v
write_parasitics -hierarchical -compress -format spef -output ${OUT_DIR}/${DESIGN_NAME}.spef
write_sdf ${OUT_DIR}/${DESIGN_NAME}.sdf
write_saif ${OUT_DIR}/${DESIGN_NAME}.saif

set N16_DIR /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals
set GDS_OUT_LAYER_MAP $N16_DIR/Tech/APR/N16ADFP_APR_ICC2/N16ADFP_APR_ICC2_Gdsout_11M.10a.map
set GDS_MERGE_FILES [list $N16_DIR/IP/stdcell/N16ADFP_StdCell/GDS/N16ADFP_StdCell.gds]
write_gds -compress -layer_map $GDS_OUT_LAYER_MAP -layer_map_format icc2 -hierarchy all -fill include -output_pin geometry -long_names -lib_cell_view frame -merge_files $GDS_MERGE_FILES ${OUT_DIR}/${DESIGN_NAME}.gds

save_block -as final_routed_design

set elapsed_time [expr { ([clock seconds] - $start_time) / 60.0 }]
puts [format "##### Done. Runtime: %.2f mins, Memory Used: %.1f GB #####" $elapsed_time [expr [mem] / 1000000.0]]
exit
