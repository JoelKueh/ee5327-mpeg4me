set DESIGN_NAME [expr {[info exists ::env(DESIGN_NAME)] ? $::env(DESIGN_NAME) : "h264_FINAL_FEW_PINS"}]
set NET         [expr {[info exists ::env(IR_NET)]      ? $::env(IR_NET)      : "VDD"}]
set BLOCK_NAME  [expr {[info exists ::env(IR_BLOCK)]    ? $::env(IR_BLOCK)    : "final_routed_design"}]

# Power budget in mW (update to your PrimeTime total once clock_network inflation is fixed)
set POWER_MW    [expr {[info exists ::env(IR_POWER_MW)] ? $::env(IR_POWER_MW) : 16.0}]

open_lib $DESIGN_NAME -read
open_block $BLOCK_NAME

# Place 4 evenly spaced virtual pads along each outer ring segment for $NET
set ring_shapes [get_shapes -quiet -of_objects [get_nets $NET] -filter "shape_use==ring"]
if {[sizeof_collection $ring_shapes] == 0} {
    puts "==>FATAL: No ring shapes found for net $NET. Check power_planning.tcl."
    exit 1
}

set pads_per_side 4
foreach_in_collection sh $ring_shapes {
    set bbox [get_attribute $sh bbox]
    set x0 [lindex $bbox 0 0]; set y0 [lindex $bbox 0 1]
    set x1 [lindex $bbox 1 0]; set y1 [lindex $bbox 1 1]
    set dx [expr {$x1 - $x0}]
    set dy [expr {$y1 - $y0}]

    for {set i 1} {$i <= $pads_per_side} {incr i} {
        set frac [expr {double($i) / ($pads_per_side + 1)}]
        if {$dx >= $dy} {
            # Horizontal ring segment
            set px [expr {$x0 + $dx * $frac}]
            set py [expr {($y0 + $y1) / 2.0}]
        } else {
            # Vertical ring segment
            set px [expr {($x0 + $x1) / 2.0}]
            set py [expr {$y0 + $dy * $frac}]
        }
        set_virtual_pad -net $NET -coordinate [list $px $py]
    }
}

analyze_power_plan -nets $NET -voltage 0.8 -power_budget $POWER_MW
