#import "@preview/lilaq:0.6.0" as lq

#let bins = (
  "Blocked",
  "-48.00–0.00",
  "0.00–1.00",
  "1.00–2.00",
  "2.00–3.00",
  "3.00–4.00",
  "4.00–5.00",
  "5.00–6.00",
  "6.00–7.00",
  "7.00–10.00",
)

#let counts = (
  0,
  603497,
  49159,
  1566,
  131,
  10,
  3,
  0,
  0,
  2,
)

#let colors = (
  rgb("#ff00ff"), // Blocked
  rgb("#2c294a"), // -48.00–0.00
  rgb("#003399"), // 0.00–1.00
  rgb("#0072bd"), // 1.00–2.00
  rgb("#006d70"), // 2.00–3.00
  rgb("#0f7a1c"), // 3.00–4.00
  rgb("#2bc44b"), // 4.00–5.00
  rgb("#ffcc33"), // 5.00–6.00
  rgb("#d99000"), // 6.00–7.00
  rgb("#ff0000"), // 7.00–10.00
)

#let ys = range(bins.len())

#lq.diagram(
  width: 11cm,
  height: 7cm,
  xlabel: [Count],
  ylabel: [Congestion Bin],
  xlim: (0, 680000),
  ylim: (-0.6, bins.len() - 0.4),
  yaxis: (
    ticks: bins.enumerate(),
    subticks: none,
  ),
  lq.hbar(
    counts,
    ys,
    fill: colors,
    stroke: none,
    width: 0.72,
  ),
  ..for (i, c) in counts.enumerate() {
    (
      lq.place(
        c + 8000,
        i,
        align: left + horizon,
        text(size: 8.5pt, fill: luma(40))[#c],
      ),
    )
  },
)
