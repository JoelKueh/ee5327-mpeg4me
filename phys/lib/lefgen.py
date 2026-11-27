#!/USR/BIN/ENv python3
"""Generate a routable hard-macro LEF for the 4 SRAM macros."""

# ==============================================================================
# PDK CONFIGURATION (Update these to match your tech LEF)
# ==============================================================================
OUTPUT_FILE = "sram_macros.lef"
GRID = 0.005             # Manufacturing grid (um)

OBS_LAYERS = ["M1", "M2"] # Lower metals completely blocked inside the macro
PIN_LAYER = "M3"          # Signal pin layer (vertical routing preferred)
PG_LAYER = "M6"           # Power/Ground stripe layer (horizontal)

PIN_WIDTH = 0.100         # Signal pin width (um)
PIN_LENGTH = 0.400        # Signal pin depth into macro (um)
PIN_PITCH = 0.560         # Center-to-center spacing (use 2x-4x track pitch)
EDGE_MARGIN = 2.000       # Clearance from macro corners (um)
OBS_CLEARANCE = 0.400     # Gap between signal pins and M3 obstruction (um)

PG_WIDTH = 1.000          # VDD/VSS stripe width (um)
VDD_NAME = "VDD"          # Power pin name (e.g., VDD, VPWR)
VSS_NAME = "VSS"          # Ground pin name (e.g., VSS, VGND)

# ==============================================================================
# MACRO DEFINITIONS (Matched to your .lib)
# ==============================================================================
MACROS = [
    {"name": "sram_128x96",  "area": 2723.3, "data_bits": 96},
    {"name": "sram_128x104", "area": 2912.7, "data_bits": 104},
    {"name": "sram_128x112", "area": 3102.2, "data_bits": 112},
    {"name": "sram_128x120", "area": 3291.6, "data_bits": 120},
]


def snap(val, grid=GRID):
    return round(round(val / grid) * grid, 4)


def build_pin_list(data_bits):
    """Split pins across bottom (inputs) and top (outputs) edges to avoid congestion."""
    bottom_pins = [
        ("CLK", "INPUT", "CLOCK"),
        ("WEN", "INPUT", "SIGNAL"),
        ("REN", "INPUT", "SIGNAL"),
        ("DFT_BYPASS", "INPUT", "SIGNAL"),
    ]
    for i in range(7):
        bottom_pins.append((f"WADDR[{i}]", "INPUT", "SIGNAL"))
    for i in range(7):
        bottom_pins.append((f"RADDR[{i}]", "INPUT", "SIGNAL"))
    for i in range(data_bits):
        bottom_pins.append((f"WDATA[{i}]", "INPUT", "SIGNAL"))

    top_pins = [(f"RDATA[{i}]", "OUTPUT", "SIGNAL") for i in range(data_bits)]
    return bottom_pins, top_pins


def format_pin(name, direction, use, layer, x1, y1, x2, y2):
    return (
        f"  PIN {name}\n"
        f"    DIRECTION {direction} ;\n"
        f"    USE {use} ;\n"
        f"    PORT\n"
        f"      LAYER {layer} ;\n"
        f"        RECT {x1:.3f} {y1:.3f} {x2:.3f} {y2:.3f} ;\n"
        f"    END\n"
        f"  END {name}\n"
    )


def generate_macro(macro):
    name = macro["name"]
    area = macro["area"]
    bottom_pins, top_pins = build_pin_list(macro["data_bits"])

    # Size width to fit all pins cleanly; derive height from target area
    max_edge_pins = max(len(bottom_pins), len(top_pins))
    min_width = (max_edge_pins - 1) * PIN_PITCH + 2 * EDGE_MARGIN + PIN_WIDTH
    width = snap(max(min_width, area ** 0.5))
    height = snap(max(area / width, 20.0))

    lines = [
        f"MACRO {name}",
        f"  CLASS BLOCK ;",
        f"  FOREIGN {name} 0.000 0.000 ;",
        f"  ORIGIN 0.000 0.000 ;",
        f"  SIZE {width:.3f} BY {height:.3f} ;",
        f"  SYMMETRY X Y R90 ;",
        "",
    ]

    # Place Bottom Edge Pins (Inputs)
    for idx, (pname, pdir, puse) in enumerate(bottom_pins):
        x1 = snap(EDGE_MARGIN + idx * PIN_PITCH)
        x2 = snap(x1 + PIN_WIDTH)
        lines.append(format_pin(pname, pdir, puse, PIN_LAYER, x1, 0.0, x2, PIN_LENGTH))

    # Place Top Edge Pins (Outputs)
    for idx, (pname, pdir, puse) in enumerate(top_pins):
        x1 = snap(EDGE_MARGIN + idx * PIN_PITCH)
        x2 = snap(x1 + PIN_WIDTH)
        y1 = snap(height - PIN_LENGTH)
        lines.append(format_pin(pname, pdir, puse, PIN_LAYER, x1, y1, x2, height))

    # Place Horizontal Power/Ground Stripes on PG_LAYER
    pg_x1, pg_x2 = snap(1.0), snap(width - 1.0)
    vdd_y1 = snap(height * 0.25)
    vdd_y2 = snap(height * 0.75)
    vss_y1 = snap(height * 0.25 + PG_WIDTH * 2)
    vss_y2 = snap(height * 0.75 - PG_WIDTH * 2)

    lines.append(
        f"  PIN {VDD_NAME}\n"
        f"    DIRECTION INOUT ;\n"
        f"    USE POWER ;\n"
        f"    PORT\n"
        f"      LAYER {PG_LAYER} ;\n"
        f"        RECT {pg_x1:.3f} {vdd_y1:.3f} {pg_x2:.3f} {snap(vdd_y1 + PG_WIDTH):.3f} ;\n"
        f"        RECT {pg_x1:.3f} {vdd_y2:.3f} {pg_x2:.3f} {snap(vdd_y2 + PG_WIDTH):.3f} ;\n"
        f"    END\n"
        f"  END {VDD_NAME}\n"
    )

    lines.append(
        f"  PIN {VSS_NAME}\n"
        f"    DIRECTION INOUT ;\n"
        f"    USE GROUND ;\n"
        f"    PORT\n"
        f"      LAYER {PG_LAYER} ;\n"
        f"        RECT {pg_x1:.3f} {vss_y1:.3f} {pg_x2:.3f} {snap(vss_y1 + PG_WIDTH):.3f} ;\n"
        f"        RECT {pg_x1:.3f} {vss_y2:.3f} {pg_x2:.3f} {snap(vss_y2 + PG_WIDTH):.3f} ;\n"
        f"    END\n"
        f"  END {VSS_NAME}\n"
    )

    # Metal Obstructions
    lines.append("  OBS")
    for layer in OBS_LAYERS:
        lines.append(f"    LAYER {layer} ;")
        lines.append(f"      RECT 0.000 0.000 {width:.3f} {height:.3f} ;")

    obs_y1 = snap(PIN_LENGTH + OBS_CLEARANCE)
    obs_y2 = snap(height - PIN_LENGTH - OBS_CLEARANCE)
    lines.append(f"    LAYER {PIN_LAYER} ;")
    lines.append(f"      RECT 0.000 {obs_y1:.3f} {width:.3f} {obs_y2:.3f} ;")
    lines.append("  END")
    lines.append(f"END {name}\n")

    return "\n".join(lines)


def main():
    header = (
        'VERSION 5.8 ;\n'
        'BUSBITCHARS "[]" ;\n'
        'DIVIDERCHAR "/" ;\n\n'
    )
    body = "\n".join(generate_macro(m) for m in MACROS)
    footer = "\nEND LIBRARY\n"

    with open(OUTPUT_FILE, "w") as f:
        f.write(header + body + footer)
    print(f"Wrote {OUTPUT_FILE} with {len(MACROS)} macros.")


if __name__ == "__main__":
    main()
