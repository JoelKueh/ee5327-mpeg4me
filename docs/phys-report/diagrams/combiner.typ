#import "../theme.typ": *

#align(center + horizon)[
  #cetz.canvas(length: 1.0cm, {
    import cetz.draw: rect, line, content, circle

    // Consistent typography & stroke settings
    let txt(body, fill: umn-dark-gray, weight: "bold") = {
      text(size: 11.5pt, weight: weight, fill: fill)[#body]
    }
    let wire-stroke = 1.1pt + umn-dark-gray
    let arrow-mark = (end: "stealth", fill: umn-dark-gray, size: 0.16)

    // Helper: Adder circle with '+'
    let plus-adder(cx, cy, r: 0.45) = {
      circle((cx, cy), radius: r, stroke: 1.2pt + umn-dark-gray, fill: white)
      line((cx - r * 0.55, cy), (cx + r * 0.55, cy), stroke: 1.1pt + umn-dark-gray)
      line((cx, cy - r * 0.55), (cx, cy + r * 0.55), stroke: 1.1pt + umn-dark-gray)
    }

    // Helper: Trapezoidal MUX (wider on left, narrower on right) with rotated MUX text
    let mux-block(cx, cy, w: 0.76, h-left: 1.42, h-right: 1.02) = {
      let x0 = cx - w / 2
      let x1 = cx + w / 2
      line(
        (x0, cy - h-left / 2),
        (x1, cy - h-right / 2),
        (x1, cy + h-right / 2),
        (x0, cy + h-left / 2),
        close: true,
        stroke: 1.2pt + umn-dark-gray,
        fill: umn-dark-gray.lighten(92%),
      )
      content((cx, cy), std.rotate(90deg, text(size: 9pt, weight: "bold", fill: umn-dark-gray)[MUX]))
    }

    // Helper: Consistent bus slash + 'L' label at (mx, my)
    // dir: "h" for horizontal wire, "v" for vertical wire; side: +1 or -1 for label side
    let bus-label(mx, my, dir: "h", side: 1, label: [$L$]) = {
      let s = 0.13
      if dir == "h" {
        line((mx - s * 0.65, my - s), (mx + s * 0.65, my + s), stroke: 1.1pt + umn-dark-gray)
        let anc = if side > 0 { "south" } else { "north" }
        content((mx, my + side * 0.16), anchor: anc, txt(label))
      } else {
        line((mx - s, my - s * 0.65), (mx + s, my + s * 0.65), stroke: 1.1pt + umn-dark-gray)
        let anc = if side > 0 { "west" } else { "east" }
        content((mx + side * 0.16, my), anchor: anc, txt(label))
      }
    }

    // Helper: Junction dot
    let dot(x, y) = {
      circle((x, y), radius: 0.075, stroke: none, fill: umn-dark-gray)
    }

    // ==========================================
    // COORDINATES
    // ==========================================
    let x-in-dot = 2.05
    let x-mux1 = 3.00
    let mux-hw = 0.38
    let mux-in-dy = 0.18
    let x-ram-ab = 4.80
    let ram-hw = 0.78
    let ram-hh = 0.72
    let x-mux23 = 6.45
    let x-add1 = 8.15
    let add-r = 0.45
    let x-junc1 = 9.25
    let x-ram-c = 9.25
    let x-add2 = 8.15
    let x-comp = 12.65
    let x-out-end = 14.35

    let y-ram-a = 8.55
    let y-ram-b = 5.45
    let y-mid-top = y-ram-a
    let y-mid-bot = y-ram-b
    let y-add1 = 7.00
    let y-ram-c = 4.65
    let y-add2 = 2.35
    let y-out2 = 0.45

    // ==========================================
    // 1. INPUT & FIRST MUX
    // ==========================================
    line((0.2, 7.00), (x-in-dot, 7.00), stroke: wire-stroke, mark: arrow-mark)
    bus-label(1.10, 7.00, dir: "h", side: 1)
    dot(x-in-dot, 7.00)

    // Input to MUX 1
    line((x-in-dot, 7.00), (x-mux1 - mux-hw, 7.00), stroke: wire-stroke, mark: arrow-mark)
    mux-block(x-mux1, 7.00)

    // MUX 1 -> RAM A (strictly orthogonal routing, evenly spaced outputs)
    let x-pre-ab = 3.68
    line((x-mux1 + mux-hw, 7.00 + mux-in-dy), (x-pre-ab, 7.00 + mux-in-dy), (x-pre-ab, y-ram-a), (x-ram-ab - ram-hw, y-ram-a), stroke: wire-stroke, mark: arrow-mark)
    bus-label(x-pre-ab, 8.00, dir: "v", side: -1)

    // MUX 1 -> RAM B (strictly orthogonal routing, evenly spaced outputs)
    line((x-mux1 + mux-hw, 7.00 - mux-in-dy), (x-pre-ab, 7.00 - mux-in-dy), (x-pre-ab, y-ram-b), (x-ram-ab - ram-hw, y-ram-b), stroke: wire-stroke, mark: arrow-mark)
    bus-label(x-pre-ab, 6.00, dir: "v", side: -1)

    // ==========================================
    // 2. RAM A, RAM B, AND INWARD MIDDLE MUXES
    // ==========================================
    // RAM A
    rect((x-ram-ab - ram-hw, y-ram-a - ram-hh), (x-ram-ab + ram-hw, y-ram-a + ram-hh), stroke: 1.2pt + umn-dark-gold, fill: umn-gold.lighten(92%))
    content((x-ram-ab, y-ram-a), txt([RAM A], fill: umn-dark-gold))

    // RAM B
    rect((x-ram-ab - ram-hw, y-ram-b - ram-hh), (x-ram-ab + ram-hw, y-ram-b + ram-hh), stroke: 1.2pt + umn-dark-gold, fill: umn-gold.lighten(92%))
    content((x-ram-ab, y-ram-b), txt([RAM B], fill: umn-dark-gold))

    // Upper-middle MUX (inward, horizontal wire straight from RAM A to top input)
    mux-block(x-mux23, y-mid-top)
    line((x-ram-ab + ram-hw, y-ram-a), (x-mux23 - mux-hw, y-mid-top + mux-in-dy), stroke: wire-stroke, mark: arrow-mark)
    bus-label(5.82, y-mid-top + mux-in-dy, dir: "h", side: 1)

    // Lower-middle MUX (inward, horizontal wire straight from RAM B to bottom input)
    mux-block(x-mux23, y-mid-bot)
    line((x-ram-ab + ram-hw, y-ram-b), (x-mux23 - mux-hw, y-mid-bot - mux-in-dy), stroke: wire-stroke, mark: arrow-mark)
    bus-label(5.82, y-mid-bot - mux-in-dy, dir: "h", side: -1)

    // Orthogonal bypass tap into evenly spaced second inputs of MUX 2 & MUX 3
    let x-tap = 5.75
    let y-bypass = 4.35
    line((x-in-dot, 7.00), (x-in-dot, y-bypass), (x-tap, y-bypass), (x-tap, y-mid-top - mux-in-dy), (x-mux23 - mux-hw, y-mid-top - mux-in-dy), stroke: wire-stroke, mark: arrow-mark)
    dot(x-tap, y-mid-bot + mux-in-dy)
    line((x-tap, y-mid-bot + mux-in-dy), (x-mux23 - mux-hw, y-mid-bot + mux-in-dy), stroke: wire-stroke, mark: arrow-mark)

    // ==========================================
    // 3. STAGE 1 ADDER, RAM C, & STAGE 2 ADDER
    // ==========================================
    // Stage 1 Adder (sums 8x8 -> 16x8)
    plus-adder(x-add1, y-add1, r: add-r)

    // MUX 2 -> Stage 1 Adder top (orthogonal)
    line((x-mux23 + mux-hw, y-mid-top), (x-add1, y-mid-top), (x-add1, y-add1 + add-r), stroke: wire-stroke, mark: arrow-mark)
    bus-label(7.52, y-mid-top, dir: "h", side: 1)

    // MUX 3 -> Stage 1 Adder bottom (orthogonal)
    line((x-mux23 + mux-hw, y-mid-bot), (x-add1, y-mid-bot), (x-add1, y-add1 - add-r), stroke: wire-stroke, mark: arrow-mark)
    bus-label(7.52, y-mid-bot, dir: "h", side: -1)

    // Stage 1 output bus
    line((x-add1 + add-r, y-add1), (x-junc1, y-add1), stroke: wire-stroke)
    dot(x-junc1, y-add1)

    // Stage 1 output -> Top comparator / direct output path
    line((x-junc1, y-add1), (x-comp - 0.35, y-add1), stroke: wire-stroke, mark: arrow-mark)
    bus-label(11.15, y-add1, dir: "h", side: 1)

    // Branch down to RAM C (stores one pass of intermediate results)
    line((x-junc1, y-add1), (x-ram-c, y-ram-c + ram-hh), stroke: wire-stroke, mark: arrow-mark)
    bus-label(x-ram-c, 5.95, dir: "v", side: 1)

    rect((x-ram-c - ram-hw, y-ram-c - ram-hh), (x-ram-c + ram-hw, y-ram-c + ram-hh), stroke: 1.2pt + umn-dark-gold, fill: umn-gold.lighten(92%))
    content((x-ram-c, y-ram-c), txt([RAM C], fill: umn-dark-gold))

    // Stage 2 Adder (sums 16x8 from RAM C and 16x8 from Stage 1 output -> 16x16)
    plus-adder(x-add2, y-add2, r: add-r)

    // Stage 1 output feeds Stage 2 Adder left input on next pass (orthogonal)
    let x-s1-to-s2 = 6.75
    dot(x-junc1, 6.25)
    line((x-junc1, 6.25), (x-s1-to-s2, 6.25), (x-s1-to-s2, y-add2), (x-add2 - add-r, y-add2), stroke: wire-stroke, mark: arrow-mark)
    bus-label(x-s1-to-s2, 4.45, dir: "v", side: -1)

    // RAM C feeds Stage 2 Adder top input (orthogonal)
    line((x-ram-c, y-ram-c - ram-hh), (x-ram-c, y-add2 + 0.80), (x-add2, y-add2 + 0.80), (x-add2, y-add2 + add-r), stroke: wire-stroke, mark: arrow-mark)
    bus-label(x-ram-c, 3.25, dir: "v", side: 1)

    // Stage 2 output goes directly to output & lower comparator (orthogonal)
    line((x-add2 + add-r, y-add2), (10.85, y-add2), (10.85, y-out2), (x-comp - 0.35, y-out2), stroke: wire-stroke, mark: arrow-mark)
    bus-label(10.85, 1.45, dir: "v", side: -1)

    // ==========================================
    // 4. SAD COMPARATORS (DASHED GROUP)
    // ==========================================
    rect(
      (x-comp - 0.62, -0.25),
      (x-comp + 0.62, 7.85),
      stroke: (paint: umn-dark-gray, thickness: 1.0pt, dash: "dashed"),
      fill: none,
    )
    content((x-comp, 8.05), anchor: "south", txt([SAD Comparators]))

    // Upper min block
    rect((x-comp - 0.35, 5.85), (x-comp + 0.35, 7.45), stroke: 1.2pt + umn-maroon, fill: umn-maroon.lighten(90%))
    content((x-comp, 6.65), std.rotate(90deg, txt([min], fill: umn-maroon)))

    line((x-comp + 0.35, 7.15), (x-out-end, 7.15), stroke: wire-stroke, mark: arrow-mark)
    content((x-out-end + 0.16, 7.15), anchor: "west", txt([min]))

    line((x-comp + 0.35, 6.15), (x-out-end, 6.15), stroke: wire-stroke, mark: arrow-mark)
    content((x-out-end + 0.16, 6.15), anchor: "west", txt([MV]))

    // Lower min block
    rect((x-comp - 0.35, 0.15), (x-comp + 0.35, 1.35), stroke: 1.2pt + umn-maroon, fill: umn-maroon.lighten(90%))
    content((x-comp, 0.75), std.rotate(90deg, txt([min], fill: umn-maroon)))

    line((x-comp + 0.35, 1.05), (x-out-end, 1.05), stroke: wire-stroke, mark: arrow-mark)
    content((x-out-end + 0.16, 1.05), anchor: "west", txt([min]))

    line((x-comp + 0.35, 0.45), (x-out-end, 0.45), stroke: wire-stroke, mark: arrow-mark)
    content((x-out-end + 0.16, 0.45), anchor: "west", txt([MV]))
  })
]
