set COMMENTED_OUT [list ]

###################################################################
# Pull from Makefile environment (with defaults for interactive runs)
###################################################################
set DESIGN_NAME [expr {[info exists ::env(DESIGN_NAME)] ? $::env(DESIGN_NAME) : "h264_FINAL"}]
set TOP_MODULE  [expr {[info exists ::env(TOP_MODULE)]  ? $::env(TOP_MODULE)  : "me_top"}]
set place_use_topo_mode 0

set IN_DIR      ./inputs/${DESIGN_NAME}
set OUT_DIR     ./outputs/${DESIGN_NAME}
set REPORT_DIR  ./reports/${DESIGN_NAME}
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

################################
# Tech & Parasitic Files (N16)
################################
set MW_TECH_FILE     /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/APR/N16ADFP_APR_ICC2/N16ADFP_APR_ICC2_11M.10a.tf
set MAX_TLUPLUS_FILE /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/RC/N16ADFP_STARRC/N16ADFP_STARRC_worst.nxtgrd
set MIN_TLUPLUS_FILE /soft/ece_soft_2/TSMCHOME/Executable_Package/Collaterals/Tech/RC/N16ADFP_STARRC/N16ADFP_STARRC_best.nxtgrd
set MW_POWER_NET     "VDD"
set MW_GROUND_NET    "VSS"

###############################
# ICC2 Tool Variables
###############################
set auto_restore_mw_cel_lib_setup true
set mw_logic1_net $MW_POWER_NET
set mw_logic0_net $MW_GROUND_NET
set legalize_auto_x_keepout_margin 0
set legalize_auto_y_keepout_margin 0
set no_row_gap 1
set_app_options -as_user_default -name time.remove_clock_reconvergence_pessimism -value true
set_host_options -max_cores 16
set_app_options -name lib.setting.compress_design_lib -value true

#### Clean previous design library ###
if {[file exists ${DESIGN_NAME}_LIB/]} { sh rm -rf ${DESIGN_NAME}_LIB/ }
file delete -force $DESIGN_NAME

### Load all reference NDMs (stdcell + sram_macros_lib.ndm) ###
set ref_lib [eval [list exec echo] [glob ndms/*.ndm]]
create_lib $DESIGN_NAME -technology $MW_TECH_FILE -ref_libs $ref_lib

# Read synthesized gate-level netlist
if {[file exists ${IN_DIR}/${DESIGN_NAME}.vg]} {
    puts "==>INFORMATION: Reading ${IN_DIR}/${DESIGN_NAME}.vg"
    read_verilog -top ${TOP_MODULE} ${IN_DIR}/${DESIGN_NAME}.vg
} else {
    puts "==>FATAL: ${IN_DIR}/${DESIGN_NAME}.vg does not exist. Exiting..."
    exit 1
}

current_block ${TOP_MODULE}
link_block

# Read SDC
if {[file exists ${IN_DIR}/${DESIGN_NAME}.sdc]} {
    puts "==>INFORMATION: Reading ${IN_DIR}/${DESIGN_NAME}.sdc"
    read_sdc ${IN_DIR}/${DESIGN_NAME}.sdc
} else {
    puts "==>FATAL: ${IN_DIR}/${DESIGN_NAME}.sdc does not exist. Exiting..."
    exit 1
}

# Optional: Read SAIF for power reporting / low-power placement
if {[file exists ${IN_DIR}/${DESIGN_NAME}_scaled.saif]} {
    read_saif ${IN_DIR}/${DESIGN_NAME}_scaled.saif -strip_path me_top_saif_tb/dut
} else {
    puts "==>FATAL: ${IN_DIR}/${DESIGN_NAME}_scaled.saif does not exist. Exiting..."
    exit 1
}

### Sanity checks ###
check_timing       >  ${REPORT_DIR}/${DESIGN_NAME}.check_timing.rpt
report_clock       >  ${REPORT_DIR}/${DESIGN_NAME}.clock.rpt
report_clock -skew >> ${REPORT_DIR}/${DESIGN_NAME}.clock.rpt

connect_pg_net -automatic
check_mv_design -pg_pin -pg_netlist

set_isolate_ports -type buffer [filter_collection [all_outputs] "direction=~out"]
set_auto_disable_drc_nets -constant false -scan false -on_clock_network false
set_voltage 0.8
set_ideal_network [all_fanout -flat -clock_tree]

### Case analysis on test_se if present ###
if {[sizeof_collection [get_ports -quiet test_se]] > 0} {
    set_case_analysis 0 test_se
}

#### Saving design before floorplanning ###
save_lib -as ${DESIGN_NAME}_import_design

#### Block-level floorplan: 360x330 um die, 310x280 um core ###
# Core area: {25 25} to {335 305}
initialize_floorplan \
    -boundary { {0 0} {0 330} {360 330} {360 0} } \
    -control_type die \
    -core_offset {25 25 25 25} \
    -use_site_row

### Manual SRAM Macro Placement & Keepout Halos ###
set sram_macros [get_cells -quiet -hierarchical -filter "is_hard_macro==true"]
set ram_a [filter_collection $sram_macros "full_name=~*ram_a*"]
set ram_b [filter_collection $sram_macros "full_name=~*ram_b*"]
set ram_c [filter_collection $sram_macros "full_name=~*ram_c*"]

if {[sizeof_collection $sram_macros] == 0 || [sizeof_collection $ram_a] != 1
    || [sizeof_collection $ram_b] != 1 || [sizeof_collection $ram_c] != 1} {
    puts "==>FATAL: No SRAM macros found in design. Exiting..."
    exit
}

# Orient small SRAMs so pins face East (into core) and large SRAM so pins face West
set_attribute $ram_a orientation R90
set_attribute $ram_b orientation R90
set_attribute $ram_c orientation MXR90

# Left side (x = 30, leaving 5 um halo from x = 25 left core edge):
# ram_a: y = 219.0 to 299.34 (5.66 um below y = 305 top core edge)
# ram_b: y = 115.0 to 195.34 (23.66 um channel below ram_a -> 13.66 um clear between 5+5 um halos)
move_objects -to {30.0 219.0} $ram_a
move_objects -to {30.0 115.0} $ram_b

# Right side (x = 285.0 to 329.73, leaving 5.27 um halo from x = 335 right core edge):
move_objects -to {285.0 215.0} $ram_c

# 5 um hard keepout halo on all sides
create_keepout_margin -type hard -outer {5 5 5 5} $sram_macros

# Snap to legal manufacturing grid/site rows and lock
legalize_placement -cells $sram_macros
check_legality -cells $sram_macros
set_attribute $sram_macros physical_status fixed

### Routing directions (N16 VHV) - set before pin placement & power planning ###
set VERTICAL_ROUTING_LAYER_LIST   "M1 M3 M5 M7 M9 M11"
set HORIZONTAL_ROUTING_LAYER_LIST "M2 M4 M6 M8 M10"
set_attribute -object [get_layers $VERTICAL_ROUTING_LAYER_LIST]   -name routing_direction -value vertical -quiet
set_attribute -object [get_layers $HORIZONTAL_ROUTING_LAYER_LIST] -name routing_direction -value horizontal -quiet

### Place block-level metal boundary pins AFTER macros are fixed ###
place_pins -self

save_block -as cp_before_power_planning

### Power planning ###
source scripts/power_planning.tcl

### Optional: Read SCANDEF if present ###
if {[file exists ${IN_DIR}/${DESIGN_NAME}.scan.def]} {
    puts "==>INFORMATION: Reading ${IN_DIR}/${DESIGN_NAME}.scan.def"
    read_def ${IN_DIR}/${DESIGN_NAME}.scan.def
} else {
    puts "==>FATAL: ${IN_DIR}/${DESIGN_NAME}.scan.def not found. Exiting..."
    exit
}

### Path group creation ###
group_path -name inputs  -from [all_inputs]
group_path -name output  -to [all_outputs]
group_path -name comb    -from [remove_from_collection [all_inputs] [all_outputs]] -to [all_outputs]
group_path -name reg2reg -from [all_registers -clock_pins] -to [all_registers -data_pins]

### Connect PG nets and verify ###
connect_pg_net -automatic
check_mv_design -pg_pin -pg_netlist

### Block-level input transition and output load ###
remove_driving_cell [remove_from_collection [all_inputs] [all_outputs]]
set_input_transition 0.05 [remove_from_collection [all_inputs] [all_outputs]]
set_load 0.03 [all_outputs]

read_parasitic_tech -tlup $MAX_TLUPLUS_FILE -name tlu_max
read_parasitic_tech -tlup $MIN_TLUPLUS_FILE -name tlu_min
set_parasitic_parameters -early_spec tlu_min -late_spec tlu_max

### Coarse placement round one ###
remove_buffer_trees -hfs_fanout_threshold 1 -all

set_app_options -name plan.place.auto_max_density            -value true
set_app_options -name plan.place.default_keepout             -value true
set_app_options -name place.coarse.auto_density_control      -value true
set_app_options -name place.coarse.max_density               -value 0.65
set_app_options -name place.coarse.congestion_driven_max_util -value 0.65
set_app_options -name place.coarse.pin_density_aware         -value true
set_app_options -name place.coarse.auto_timing_control       -value true
set_app_options -name place.coarse.balance_registers         -value true
set_app_options -name place.coarse.congestion_layer_aware    -value true

set_app_options -name place_opt.congestion.effort  -value high
set_app_options -name place_opt.final_place.effort -value high

create_placement -timing_driven -congestion -congestion_effort high
connect_pg_net

### Global routing congestion map ###
route_global -congestion_map_only true

save_block -as cp_done

###### Reporting ###########
report_power      > ${REPORT_DIR}/${DESIGN_NAME}_power.rpt
report_timing     > ${REPORT_DIR}/${DESIGN_NAME}.timing.rpt
report_congestion > ${REPORT_DIR}/${DESIGN_NAME}_congestion_cp1.rpt
report_design     > ${REPORT_DIR}/${DESIGN_NAME}_design_cp1.rpt
report_clocks     > ${REPORT_DIR}/${DESIGN_NAME}_clock_cp1.rpt
report_qor        > ${REPORT_DIR}/${DESIGN_NAME}_qor_cp1.rpt

##### Writing output files ######
write_verilog -exclude {scalar_wire_declarations leaf_module_declarations pg_objects end_cap_cells well_tap_cells filler_cells pad_spacer_cells physical_only_cells cover_cells} -hierarchy all ${OUT_DIR}/${DESIGN_NAME}.PostFloorplan.v
write_sdc -nosplit -output ${OUT_DIR}/${DESIGN_NAME}.sdc

if {$place_use_topo_mode == 1} {
    remove_cell [get_flat_cell * -filter "design_type==lib_cell"]
    write_def -include {blockages specialnets vias cut_metal} -include_physical_status placed ${OUT_DIR}/${DESIGN_NAME}.PostFloorplan.DEF
    write_def -exclude {cells} ${OUT_DIR}/${DESIGN_NAME}.PostFloorplan_full.DEF
} else {
    ## Tightened logical DRCs so ICC2 builds real buffer trees for stall/clear ##
    set_max_transition  0.15 [current_design]
    set_max_capacitance 0.08 [current_design]
    set_max_fanout      32   [current_design]

    set_app_options -name place_opt.initial_place.effort           -value high
    set_app_options -name place_opt.flow.enable_multibit_banking   -value true
    set_app_options -name place.coarse.tns_driven_placement        -value true
    set_app_options -name place_opt.initial_place.buffering_aware  -value true
    set_app_options -name place_opt.initial_drc.global_route_based -value true

    ### Optimizing logical DRCs (builds HFN buffer trees) & final placement ###
    set_app_options -name place.legalize.enable_prerouted_net_check -value false
    set_clock_uncertainty -setup 0.12 [get_clocks clk]
    place_opt -from initial_drc -to initial_opto
    place_opt -from final_place
    set_clock_uncertainty -setup 0.05 [get_clocks clk]

    ##### Reporting #############
    report_qor        > ${REPORT_DIR}/${DESIGN_NAME}_qor_final_place.rpt
    report_power      > ${REPORT_DIR}/${DESIGN_NAME}_power_final_place.rpt
    report_timing     > ${REPORT_DIR}/${DESIGN_NAME}.timing_final_place.rpt
    report_congestion > ${REPORT_DIR}/${DESIGN_NAME}_congestion_final_place.rpt

    #### Saved block for CTS / Route / Sign-off ####
    save_block -as placement_done
}

set elapsed_time [expr { ([clock seconds] - $start_time) / 60.0 }]
puts [format "##### Done. Runtime: %.2f mins, Memory Used: %.1f GB #####" $elapsed_time [expr [mem] / 1000000.0]]
exit
