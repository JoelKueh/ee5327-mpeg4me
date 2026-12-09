set COMMENTED_OUT [list ]

###################################################################
# Pull from environment (with defaults for interactive runs)
###################################################################
set DESIGN_NAME [expr {[info exists ::env(DESIGN_NAME)] ? $::env(DESIGN_NAME) : "h264_FINAL_FEW_PINS"}]
set TOP_MODULE  [expr {[info exists ::env(TOP_MODULE)]  ? $::env(TOP_MODULE)  : "me_top"}]

set IN_DIR      ./inputs/${DESIGN_NAME}
set OUT_DIR     ./outputs/${DESIGN_NAME}
set REPORT_DIR  ./reports/${DESIGN_NAME}
set SRAM_DB     ./lib/sram_macros.db

set VERILOG_FILE ${IN_DIR}/${DESIGN_NAME}.v
set SDC_FILE     ${IN_DIR}/${DESIGN_NAME}.sdc
set SDF_FILE     ${IN_DIR}/${DESIGN_NAME}.sdf
set SAIF_FILE    ${IN_DIR}/${DESIGN_NAME}_scaled.saif
set SPEF_MAX     ${IN_DIR}/${DESIGN_NAME}.spef.${TOP_MODULE}.tlu_max_25.spef.gz
set SPEF_MIN     ${IN_DIR}/${DESIGN_NAME}.spef.${TOP_MODULE}.tlu_min_25.spef.gz

puts "Hostname : [info hostname]"
puts "Design   : ${DESIGN_NAME} (Top: ${TOP_MODULE})"

###################################################################
# Fail-fast helper: abort with exit 1 if file missing or load fails
###################################################################
proc require_file {path desc} {
    if {![file exists $path]} {
        puts "==>FATAL: Missing ${desc}: ${path}. Exiting..."
        exit 1
    }
}

proc load_spef {path args} {
    require_file $path "SPEF file"
    puts "==>INFORMATION: Reading parasitics ${path}"
    if {![eval read_parasitics $args -format SPEF [list $path]]} {
        puts "==>FATAL: read_parasitics failed on ${path}. Exiting..."
        exit 1
    }
}

###################################################################
# Directory housekeeping
###################################################################
foreach dir [list $OUT_DIR $REPORT_DIR] {
    if {![file isdirectory $dir]} {
        file mkdir $dir
    }
    sh rm -rf ${dir}/*
}
redirect -file /dev/null {set start_time [clock seconds]}

###################################################################
# Add SRAM macro library to link_path
###################################################################
require_file $SRAM_DB "SRAM macro DB"
lappend link_path $SRAM_DB

###################################################################
# Read post-APR gate-level netlist and link
###################################################################
require_file $VERILOG_FILE "post-APR Verilog netlist"
puts "==>INFORMATION: Reading ${VERILOG_FILE}"
if {![read_verilog $VERILOG_FILE]} {
    puts "==>FATAL: read_verilog failed on ${VERILOG_FILE}. Exiting..."
    exit 1
}

enable_primetime_icc_consistency_settings
current_design ${TOP_MODULE}
if {![link_design]} {
    puts "==>FATAL: link_design failed for ${TOP_MODULE} (check unresolved references / link_path). Exiting..."
    exit 1
}
set default_groups [get_path_groups]

###################################################################
# Read constraints (SDC)
###################################################################
require_file $SDC_FILE "SDC constraints"
puts "==>INFORMATION: Reading ${SDC_FILE}"
if {![read_sdc $SDC_FILE]} {
    puts "==>FATAL: read_sdc failed on ${SDC_FILE}. Exiting..."
    exit 1
}

set_clock_uncertainty 0.0 [all_clocks]

###################################################################
# Read back-annotated delay file (SDF)
###################################################################
# require_file $SDF_FILE "SDF delay file"
# puts "==>INFORMATION: Reading ${SDF_FILE}"
# if {![read_sdf -analysis_type bc_wc $SDF_FILE]} {
#     puts "==>FATAL: read_sdf failed on ${SDF_FILE}. Exiting..."
#     exit 1
# }

###################################################################
# Power setup & switching activity (SAIF)
###################################################################
set power_enable_analysis true

require_file $SAIF_FILE "SAIF switching activity file"
puts "==>INFORMATION: Reading ${SAIF_FILE}"
if {![read_saif $SAIF_FILE -strip_path me_top_saif_tb/dut]} {
    puts "==>FATAL: read_saif failed on ${SAIF_FILE} with -strip_path me_top_saif_tb/dut. Exiting..."
    exit 1
}

###################################################################
# Verify both SPEF files exist up front and load max SPEF
###################################################################
require_file $SPEF_MAX "max SPEF"
require_file $SPEF_MIN "min SPEF"
load_spef $SPEF_MAX

###################################################################
# Operating conditions & path groups
###################################################################
set_operating_conditions -max tt0p8v25c -min tt0p8v25c

group_path -name inputs  -from [all_inputs]
group_path -name output  -to [all_outputs]
group_path -name comb    -from [all_inputs] -to [all_outputs]
group_path -name reg2reg -from [all_registers -clock_pins] -to [all_registers -data_pins]

###################################################################
# Nominal Setup & Hold Timing
###################################################################
foreach_in_collection group [remove_from_collection [get_path_groups] $default_groups] {
    set group_name [get_object_name $group]
    if {[sizeof_collection [get_timing_paths -group $group_name]]} {
        redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.timing_setup.rpt {
            report_timing -nosplit -capacitance -transition_time -significant_digits 2 -input_pins -nets -group $group_name
        }
    }
}

remove_annotated_parasitics -all
load_spef $SPEF_MIN

foreach_in_collection group [remove_from_collection [get_path_groups] $default_groups] {
    set group_name [get_object_name $group]
    if {[sizeof_collection [get_timing_paths -group $group_name]]} {
        redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.timing_hold.rpt {
            report_timing -delay_type min -nosplit -capacitance -transition_time -significant_digits 2 -input_pins -nets -group $group_name
        }
    }
}

remove_annotated_parasitics -all
load_spef $SPEF_MAX -keep_capacitive_coupling

###################################################################
# Power Analysis (Averaged)
###################################################################
set power_analysis_mode averaged

redirect -file ${REPORT_DIR}/${DESIGN_NAME}.power.rpt              { report_power }
redirect -file ${REPORT_DIR}/${DESIGN_NAME}.power_vth.rpt          { report_threshold_voltage_group }
redirect -file ${REPORT_DIR}/${DESIGN_NAME}.power_leakage_vth.rpt  { report_power -threshold_voltage_group }
redirect -file ${REPORT_DIR}/${DESIGN_NAME}.power_clock_gating.rpt { report_clock_gate_savings }

###################################################################
# OCV Setup & Hold Timing
###################################################################
set_operating_conditions -analysis_type on_chip_variation -max tt0p8v25c -min tt0p8v25c

foreach_in_collection group [remove_from_collection [get_path_groups] $default_groups] {
    set group_name [get_object_name $group]
    if {[sizeof_collection [get_timing_paths -group $group_name]]} {
        redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.timing_ocv_setup.rpt {
            report_timing -nosplit -capacitance -transition_time -significant_digits 2 -input_pins -nets -group $group_name
        }
    }
}

remove_annotated_parasitics -all
load_spef $SPEF_MIN -keep_capacitive_coupling

foreach_in_collection group [remove_from_collection [get_path_groups] $default_groups] {
    set group_name [get_object_name $group]
    if {[sizeof_collection [get_timing_paths -group $group_name]]} {
        redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.timing_ocv_hold.rpt {
            report_timing -delay_type min -nosplit -capacitance -transition_time -significant_digits 2 -input_pins -nets -group $group_name
        }
    }
}

remove_annotated_parasitics -all
load_spef $SPEF_MAX -keep_capacitive_coupling

###################################################################
# Timing Derates (Fixed: -net_delay -late 1.1)
###################################################################
set_timing_derate -cell_delay -early 0.9
set_timing_derate -cell_delay -late  1.05
set_timing_derate -net_delay  -early 0.95
set_timing_derate -net_delay  -late  1.1

foreach_in_collection group [remove_from_collection [get_path_groups] $default_groups] {
    set group_name [get_object_name $group]
    if {[sizeof_collection [get_timing_paths -group $group_name]]} {
        redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.timing_derated_setup.rpt {
            report_timing -nosplit -capacitance -transition_time -significant_digits 2 -input_pins -nets -group $group_name
        }
    }
}

remove_annotated_parasitics -all
load_spef $SPEF_MIN -keep_capacitive_coupling

foreach_in_collection group [remove_from_collection [get_path_groups] $default_groups] {
    set group_name [get_object_name $group]
    if {[sizeof_collection [get_timing_paths -group $group_name]]} {
        redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.timing_derated_hold.rpt {
            report_timing -delay_type min -nosplit -capacitance -transition_time -significant_digits 2 -input_pins -nets -group $group_name
        }
    }
}

remove_annotated_parasitics -all
load_spef $SPEF_MAX -keep_capacitive_coupling

###################################################################
# SI & Noise Analysis (Max & Min SPEF)
###################################################################
set_app_var si_enable_analysis true
set timing_save_pin_arrival_and_slack true

redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.si_analysis.rpt { report_si_bottleneck }

set_noise_parameters -include_beyond_rails -enable_propagation -analysis_type all
redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.check_noise.rpt { check_noise -beyond_rail }
redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.noise.rpt       { report_noise }

remove_annotated_parasitics -all
load_spef $SPEF_MIN -keep_capacitive_coupling

redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.si_analysis.rpt { report_si_bottleneck }
redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.check_noise.rpt { check_noise -beyond_rail }
redirect -append -file ${REPORT_DIR}/${DESIGN_NAME}.noise.rpt       { report_noise }

###################################################################
# Save Session & Archive Reports
###################################################################
puts "==>INFORMATION: Saving session to ${OUT_DIR}/${DESIGN_NAME}.session"
save_session ${OUT_DIR}/${DESIGN_NAME}.session

sh zip -j -u ${REPORT_DIR}/EE5327_Signoff_[getenv LOGNAME]_${DESIGN_NAME}.zip \
    ${REPORT_DIR}/*.timing*.rpt \
    ${REPORT_DIR}/*.power.rpt \
    ${REPORT_DIR}/*.power_leakage_vth.rpt \
    ${REPORT_DIR}/*.power_clock_gating.rpt \
    ${REPORT_DIR}/*.si_analysis.rpt \
    ${REPORT_DIR}/*.noise.rpt

set elapsed_time [expr { ([clock seconds] - $start_time) / 60.0 }]
puts [format "##### Done. Runtime: %.2f mins, Memory Used: %.1f GB #####" $elapsed_time [expr [mem] / 1000000.0]]
exit
