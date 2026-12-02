###################################################################
# These environment variables must be set before runnning
set DESIGN_NAME "h264_FINAL_FEW_PINS"
set TOP_MODULE  "me_top"

set OUT_DIR ./outputs/${DESIGN_NAME}
set REPORT_DIR ./reports/${DESIGN_NAME}
set LOG_DIR ./logs/${DESIGN_NAME}

###################################################################
# Setup
read_netlist ./lib/N16ADFP_StdCell.v -library
read_netlist ./lib/sram_atpg_model.v -library
read_netlist ./outputs/h264_ring/h264_ring.vg
run_build_model me_top

add_nofaults -module sram_128x96
add_nofaults -module sram_128x104
add_nofaults -module sram_128x112
add_nofaults -module sram_128x120

###################################################################
# Run
read_test_protocol ./outputs/h264_ring/h264_ring.spf
set_faults -fault_coverage
set_atpg -abort_limit 300 -merge high
run_atpg -auto

###################################################################
# Report
write_patterns ${OUT_DIR}/${DESIGN_NAME}.patterns.stil -format stil -replace
report_summaries > ${REPORT_DIR}/${DESIGN_NAME}.tmax_summary.rpt
report_faults -all > ${REPORT_DIR}/${DESIGN_NAME}.faults.rpt

puts "##### TetraMAX ATPG Completed Successfully #####"
