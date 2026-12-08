#import "../theme.typ": *

#align(center + horizon)[
  #cetz.canvas(length: 1.0cm, {
    import cetz.draw: rect, line, content, circle, hobby

    // Consistent typography & stroke settings
    let txt(body, fill: umn-dark-gray, weight: "bold") = {
      text(size: 12pt, weight: weight, fill: fill)[#body]
    }
    let wire-stroke = 1.1pt + umn-dark-gray
    let arrow-mark = (end: "stealth", fill: umn-dark-gray, size: 0.16)

    // Helper: Adder circle with '+'
    let plus-adder(cx, cy, r: 0.45) = {
      circle((cx, cy), radius: r, stroke: 1.2pt + umn-dark-gray, fill: white)
      line((cx - r * 0.55, cy), (cx + r * 0.55, cy), stroke: 1.1pt + umn-dark-gray)
      line((cx, cy - r * 0.55), (cx, cy + r * 0.55), stroke: 1.1pt + umn-dark-gray)
    }

    // Helper: Trapezoidal MUX (wider on left, narrower on right)
    let mux-block(cx, cy, w: 0.65, h-left: 1.25, h-right: 0.85) = {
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
      content((cx, cy), text(size: 10.5pt, weight: "bold", fill: umn-dark-gray)[MUX])
    }

    // Helper: Consistent bus slash + 'L' label at midpoint (mx, my)
    // dir: "h" for horizontal wire, "v" for vertical wire; side: +1 or -1 for label side
    let bus-label(mx, my, dir: "h", side: 1, label: [$L$]) = {
      let s = 0.14
      if dir == "h" {
        line((mx - s * 0.7, my - s), (mx + s * 0.7, my + s), stroke: 1.1pt + umn-dark-gray)
        content((mx, my + side * 0.34), txt(label))
      } else {
        line((mx - s, my - s * 0.7), (mx + s, my + s * 0.7), stroke: 1.1pt + umn-dark-gray)
        content((mx + side * 0.34, my), txt(label))
      }
    }

    // Helper: Junction dot
    let dot(x, y) = {
      circle((x, y), radius: 0.08, stroke: none, fill: umn-dark-gray)
    }

    // ==========================================
    // COORDINATES
    // ==========================================
    let x-in-dot = 2.35
    let x-mux1 = 3.25
    let x-ram-ab = 4.85
    let x-mux23 = 6.55
    let x-add-top = 8.05
    let x-junc-top = 9.15
    let x-mux4 = 9.85
    let x-add-bot = 8.05
    let x-ram-c = 7.45
    let x-comp = 11.75

    let y-ram-a = 8.4
    let y-ram-b = 5.4
    let y-mid-top = 7.65
    let y-mid-bot = 6.15
    let y-add1 = 6.9
    let y-add2 = 3.65
    let y-ram-c = 1.65
    let y-sad16 = 0.55

    // ==========================================
    // 1. INPUT & FIRST MUX
    // ==========================================
    content((0.95, 7.25), txt([$8 times 8$ SAD]))
    line((0.2, 6.9), (x-in-dot, 6.9), stroke: wire-stroke, mark: arrow-mark)
    bus-label(1.25, 6.9, dir: "h", side: 1)
    dot(x-in-dot, 6.9)

    // Input to MUX 1
    line((x-in-dot, 6.9), (x-mux1 - 0.325, 6.9), stroke: wire-stroke, mark: arrow-mark)
    mux-block(x-mux1, 6.9, w: 0.65, h-left: 1.35, h-right: 0.95)

    // MUX 1 -> RAM A
    line((x-mux1 + 0.325, 7.2), (4.05, y-ram-a), (x-ram-ab - 0.75, y-ram-a), stroke: wire-stroke, mark: arrow-mark)
    bus-label(4.05, 8.05, dir: "v", side: -1)

    // MUX 1 -> RAM B
    line((x-mux1 + 0.325, 6.6), (4.05, y-ram-b), (x-ram-ab - 0.75, y-ram-b), stroke: wire-stroke, mark: arrow-mark)
    bus-label(4.05, 5.75, dir: "v", side: -1)

    // ==========================================
    // 2. RAM A, RAM B, AND MIDDLE MUXES
    // ==========================================
    // RAM A
    rect((x-ram-ab - 0.75, y-ram-a - 0.7), (x-ram-ab + 0.75, y-ram-a + 0.7), stroke: 1.2pt + umn-dark-gold, fill: umn-gold.lighten(92%))
    content((x-ram-ab, y-ram-a), txt([RAM A], fill: umn-dark-gold))

    // RAM B
    rect((x-ram-ab - 0.75, y-ram-b - 0.7), (x-ram-ab + 0.75, y-ram-b + 0.7), stroke: 1.2pt + umn-dark-gold, fill: umn-gold.lighten(92%))
    content((x-ram-ab, y-ram-b), txt([RAM B], fill: umn-dark-gold))

    // Upper-middle MUX (MUX 2)
    mux-block(x-mux23, y-mid-top, w: 0.65, h-left: 1.15, h-right: 0.8)
    line((x-ram-ab + 0.75, y-ram-a), (x-mux23 - 0.325, y-ram-a), stroke: wire-stroke, mark: arrow-mark)
    bus-label(5.9, y-ram-a, dir: "h", side: 1)

    // Tap from 8x8 SAD input down & across into MUX 2 bottom & MUX 3 top
    let x-tap = 5.75
    line((x-in-dot, 6.9), (x-in-dot, 4.45), (x-tap, 4.45), (x-tap, 7.35), (x-mux23 - 0.325, 7.35), stroke: wire-stroke, mark: arrow-mark)
    dot(x-tap, 6.45)
    line((x-tap, 6.45), (x-mux23 - 0.325, 6.45), stroke: wire-stroke, mark: arrow-mark)

    // Lower-middle MUX (MUX 3)
    mux-block(x-mux23, y-mid-bot, w: 0.65, h-left: 1.15, h-right: 0.8)
    line((x-ram-ab + 0.75, y-ram-b), (x-mux23 - 0.325, y-ram-b), stroke: wire-stroke, mark: arrow-mark)
    bus-label(5.9, y-ram-b, dir: "h", side: -1)

    // ==========================================
    // 3. UPPER ADDER & ACCUMULATION LOOP (RAM C)
    // ==========================================
    plus-adder(x-add-top, y-add1, r: 0.45)

    // MUX 2 & MUX 3 -> Upper Adder
    line((x-mux23 + 0.325, y-mid-top), (x-add-top, y-mid-top), (x-add-top, y-add1 + 0.45), stroke: wire-stroke, mark: arrow-mark)
    bus-label(7.45, y-mid-top, dir: "h", side: 1)

    line((x-mux23 + 0.325, y-mid-bot), (x-add-top, y-mid-bot), (x-add-top, y-add1 - 0.45), stroke: wire-stroke, mark: arrow-mark)
    bus-label(7.45, y-mid-bot, dir: "h", side: -1)

    // Upper Adder output + label
    content((x-add-top + 0.55, y-add1 + 0.85), txt([$8 times 16$ and $16 times 8$\nSAD]))
    line((x-add-top + 0.45, y-add1), (x-junc-top, y-add1), stroke: wire-stroke)
    dot(x-junc-top, y-add1)

    // Branch to top comparator
    line((x-junc-top, y-add1), (x-comp - 0.35, y-add1), stroke: wire-stroke, mark: arrow-mark)
    bus-label(10.65, y-add1, dir: "h", side: 1)

    // Branch down to Lower Adder top + tap to MUX 4 top
    line((x-junc-top, y-add1), (x-junc-top, 4.95), (x-add-bot, 4.95), (x-add-bot, y-add2 + 0.45), stroke: wire-stroke, mark: arrow-mark)
    dot(x-junc-top, 4.95)
    line((x-junc-top, 4.95), (x-mux4 - 0.325, 4.95), stroke: wire-stroke, mark: arrow-mark)

    // Lower Adder
    plus-adder(x-add-bot, y-add2, r: 0.45)

    // MUX 4 (right of lower adder)
    mux-block(x-mux4, 3.65, w: 0.65, h-left: 1.15, h-right: 0.8)
    line((x-add-bot + 0.45, y-add2), (x-mux4 - 0.325, y-add2), stroke: wire-stroke, mark: arrow-mark)
    bus-label(8.95, y-add2, dir: "h", side: -1)

    // MUX 4 output -> RAM C
    line((x-mux4, 3.075), (x-mux4, y-ram-c), (x-ram-c + 0.75, y-ram-c), stroke: wire-stroke, mark: arrow-mark)
    bus-label(9.1, y-ram-c, dir: "h", side: 1)

    // RAM C
    rect((x-ram-c - 0.75, y-ram-c - 0.7), (x-ram-c + 0.75, y-ram-c + 0.7), stroke: 1.2pt + umn-dark-gold, fill: umn-gold.lighten(92%))
    content((x-ram-c, y-ram-c), txt([RAM C], fill: umn-dark-gold))

    // RAM C output -> Lower Adder bottom & 16x16 SAD path
    let x-c-bus = 6.25
    line((x-ram-c - 0.75, y-ram-c), (x-c-bus, y-ram-c), (x-c-bus, y-add2), (x-add-bot - 0.45, y-add2), stroke: wire-stroke, mark: arrow-mark)
    bus-label(x-c-bus, 2.65, dir: "v", side: 1)
    dot(x-c-bus, y-sad16)

    // 16x16 SAD bottom wire -> right comparator
    line((x-c-bus, y-sad16), (x-comp - 0.35, y-sad16), stroke: wire-stroke, mark: arrow-mark)
    content((8.55, y-sad16 + 0.34), txt([$16 times 16$ SAD]))

    // 16x16 SAD to next level branch
    dot(10.85, y-sad16)
    line((10.85, y-sad16), (10.85, 2.35), (12.85, 2.35), stroke: wire-stroke, mark: arrow-mark)
    bus-label(12.25, 2.35, dir: "h", side: 1)
    content((11.85, 3.05), txt([$16 times 16$ SAD\nto next level]))

    // ==========================================
    // 4. SAD COMPARATORS (DASHED GROUP)
    // ==========================================
    rect(
      (x-comp - 0.6, -0.15),
      (x-comp + 0.6, 7.65),
      stroke: (paint: umn-dark-gray, thickness: 1.0pt, dash: "dashed"),
      fill: none,
    )
    content((x-comp, 8.05), txt([SAD Comparators]))

    // Upper min block
    rect((x-comp - 0.35, 5.75), (x-comp + 0.35, 7.35), stroke: 1.2pt + umn-maroon, fill: umn-maroon.lighten(90%))
    content((x-comp, 6.55), rotate(90deg, txt([min], fill: umn-maroon)))

    line((x-comp + 0.35, 7.05), (12.85, 7.05), stroke: wire-stroke, mark: arrow-mark)
    content((13.95, 7.05), txt([$min_{8 times 16 text(SAD)}$ / $min_{16 times 8 text(SAD)}$]))

    line((x-comp + 0.35, 6.05), (12.85, 6.05), stroke: wire-stroke, mark: arrow-mark)
    content((13.65, 6.05), txt([$MV_{8 times 16}$ / $MV_{16 times 8}$]))

    // Lower min block
    rect((x-comp - 0.35, 0.15), (x-comp + 0.35, 1.35), stroke: 1.2pt + umn-maroon, fill: umn-maroon.lighten(90%))
    content((x-comp, 0.75), rotate(90deg, txt([min], fill: umn-maroon)))

    line((x-comp + 0.35, 1.05), (12.85, 1.05), stroke: wire-stroke, mark: arrow-mark)
    content((13.65, 1.05), txt([$min_{16 times 16 text(SAD)}$]))

    line((x-comp + 0.35, 0.45), (12.85, 0.45), stroke: wire-stroke, mark: arrow-mark)
    content((13.45, 0.45), txt([$MV_{16 times 16}$]))
  })
]
