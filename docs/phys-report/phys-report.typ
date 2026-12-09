#import "@preview/cetz:0.3.4"

#set page(paper: "us-letter", margin: 0.75in)
#set text(size: 12pt)
#show raw.where(block: true): it => block(
  fill: luma(240),
  inset: 10pt,
  radius: 4pt,
  width: 100%,
  it
)

#align(center)[
  #text(size: 16pt, weight: "bold")[
    EE5327 VLSI Design Project, Report 2
  ]

  Submitted by: Joel Kuehne, Email ID: kuehn348\@umn.edu
]

= Introduction

Motion estimation is the most computationally intensive task in H.264/H.265 video encoding,
accounting for around 80% of the total computational cost for video encoding @one-bit. As the
name implies, motion estimators improve encoding efficiency by identifying movement over time in
the source video. The objective of any motion estimation algorithm is to produce an array of 
optimal motion vectors (MVs) that describe change over time between the current frame and a
previous reference frame. Compression standards like Advanced Video Coding (AVC/H.264) and
High Efficiency Video Coding (HEVC/H.265) support variable-block-size prediction. In H.264, a
variable-block-size motion estimation algorithm produces the optimal displacement vector for 
each 16x16 macroblock and all of its supported subdivisions (4x4, 4x8, 8x4, 8x8, 8x16, and 16x8).

#figure(
  include "diagrams/h264.typ",
  caption: [H.264 block matching with all possible subdivisions.]
)

#pagebreak()

Formally, finding the best motion vector can be modeled as finding the minimum of a distance
objective function over a finite search window. Sum of Absolute Differences (SAD) is
the objective function of choice for almost all motion estimation algorithms. Various architectures
and algorithms have been proposed for efficient motion estimation. In hardware, fast-search
algorithms such as three-step search (TSS), four-step search (4SS), and diamond search (DS) achieve
better computational efficiency by performing a sequential search of the objective function.
Advanced fast-search algorithms like Enhanced Predictive Zonal Search (EPZS) and variants of the
cross-diamond-hexagonal search achieve high encoding efficiency at a lower compute cost @hwmds.
These advanced fast-search algorithms work well in software, but do not map well to hardware.

Many fast-search motion estimation algorithms assume a unimodal objective function with a global
minimum. This assumption is often invalid for real video @key. Full-search motion estimation
abandons this sequential search approach and produces the absolute minimum over the finite search
window by computing and comparing all possible SAD results for every subdivision of every
macroblock. Because full-search motion estimation is guaranteed to find the minimum SAD over
the search space, it achieves higher encoding efficiencies than sequential fast-search methods.

= Design Description

== Reference Design

The key idea behind the architecture proposed in @key
is that SAD results for small block sizes can be merged to form
SAD results for larger blocks. Data is streamed into a compute module that computes first-level
SADs directly. Data from the first-level SADs is merged recursively in a series of summation
modules that build larger SADs from smaller SADs. Various SAD comparators are placed along the
datapath to extract the minimum SAD value and associated motion vector.

#figure(
  include "diagrams/reference.typ",
  caption: [Diagram of the original datapath used in @key.]
)

#pagebreak()

At the core of this design is the SAD computation module, which computes the small 4x4 and 8x8
SADs directly with four large processing arrays. Each array computes all possible 4x4 SAD
values for one 4x4 region of the current block. By merging the results of these 4x4 regions
together, the paper computes the 8x8 SAD values for a full 8x8 region of the current block.

#figure(
  include "diagrams/pe_array.typ",
  caption: [Architecture of the PE array. Reconfigurable in $x$ to match the size of the search window.]
)

Each processing engine (PE) in the array computes a full 4x1 SAD every cycle (an 8-element, 8-bit SUM
reduction tree). The width of the processing engine array is chosen so that it can process one row of
the reference frame in every cycle. After a three-cycle warm-up period, one 64-element
row of 4x4 SAD values is sent on the output on every cycle. Each array therefore contains 256 PEs.

The SAD Computation module instantiates four of these arrays so that it can compute one 8x8 row of SADs on
every cycle. To generate 16x16 and larger SADs, the reference design merges smaller SADs in SAD Summation
modules across multiple passes of the reference frame. Values from previous passes are stored in SRAMs to
support this. The rows of SAD values are sent to the SAD Comparator module, which performs a pipelined
64-to-1 MIN reduction to compute the optimal motion vector for the row. The optimal motion vector for
the entire 64x64 search window is stored in a register.

#pagebreak()

== Modified Design

This original architecture is very large. To reduce the size of my design, I first reduced the
computational complexity of the original problem:

1. Instead of using a 64x64 search window (as is done in the paper), my design
   uses a much smaller 32x32 search window. Immediately, this halves the width of my datapath and
   reduces the size of every SRAM to one quarter of what it was originally.

2. Instead of implementing the entirety of HEVC/H.265, my design implements AVC/H.264.
   This allows us to ignore block sizes larger than 16x16 and cut two of the three SAD summation
   units and six of the nine SRAM cells.

Even with these changes, the original architecture is still far too large. To reduce the area further,
I tried to cut down the size of the SAD Computation module and the massive PE arrays. In Report 1, I
reduced the size of the SAD Computation module by replacing two of the PE arrays with SRAMs, halving
the throughput of the design. Since then, I discovered that redesigning the PE array modules greatly
improved area and SRAM routability. My new design merges the four rows in the PE array into one, allowing
the large adder trees to be reused across multiple cycles.

#figure(
  include "diagrams/pe.typ",
  caption: [Architecture of the updated PE. One adder tree computes the results for all four rows.]
)

#pagebreak()

The updated PE architecture uses a modified input schedule. The current block data changes on every cycle
as it rotates through the array circular buffer, but the reference block data changes on one in every four
cycles as the accumulator registers are updated. Each array produces one, contiguous row of SAD values
every four cycles. This output is stored in a hold register and multiplexed onto a quarter-width bus with a 4-element
strided output pattern.

This particular output schedule allows us to cut the width of the datapath in the SAD Comparator and SAD
Summation modules by four and allows us to achieve nearly a 4x reduction in area (consistent with the
4x reduction in throughput from the PE reconfiguration). Another benefit of this 4-cycle output schedule
is that it allows us to fold the SRAMs that stored intermediate SAD results. The original design uses
32-word, 480-bit SRAMs. The updated design uses 128-word, 120-bit SRAMs (greatly improving SRAM bit density
and routability).

== IO / Block Diagram

The design accepts streams of pixels from the reference and current frames with a stall signal and returns
motion vectors to the caller on valid interfaces (no backpressure support).

#figure(
  table(
    columns: (auto, auto, auto, 1fr),
    align: (left, center, right, left),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Port*], [*Dir*], [*Width*], [*Description*]
    ),
    [`clk`], [In], [1], [System clock],
    [`clear`], [In], [1], [Synchronous clear],
    [`stall`], [In], [1], [Pipeline stall],
    [`subcycle_idx`], [In], [2], [Subcycle index (0–3) driven by wrapping module],
    [`rb_in`], [In], [80], [Reference block input; 1/4 of the 39-pel row per subcycle],
    [`cb_in`], [In], [32], [Current block input; one 4-pel CB row per subcycle],
    [`result_4x4_valid`], [Out], [4], [Valid outputs for 4×4 comparators],
    [`result_4x8_valid`], [Out], [2], [Valid outputs for 4×8 comparators],
    [`result_8x4_valid`], [Out], [2], [Valid outputs for 8×4 comparators],
    [`result_8x8_valid`], [Out], [1], [Valid output for 8×8 comparator],
    [`result_16x8_valid`], [Out], [1], [Valid output for 16×8 comparator],
    [`result_16x16_valid`], [Out], [1], [Valid output for 16×16 comparator],
    [`result_16x8_id`], [Out], [2], [Metadata ID for combined 16×8 SADs],
    [`result_16x16_sb_idx`], [Out], [2], [Sub-block index metadata for combined 16×16 SAD],
    [`result_mv_4x4`], [Out], [40], [Motion vectors for 4×4 comparators],
    [`result_mv_4x8`], [Out], [20], [Motion vectors for 4×8 comparators],
    [`result_mv_8x4`], [Out], [20], [Motion vectors for 8×4 comparators],
    [`result_mv_8x8`], [Out], [10], [Motion vector for 8×8 comparator],
    [`result_mv_16x8`], [Out], [10], [Motion vector for 16×8 comparator],
    [`result_mv_16x16`], [Out], [10], [Motion vector for 16×16 comparator],
  ),
  caption: [Port list for the top module of the motion estimation design.],
)

My design keeps the structure used by the reference design, but drops the two later summation stages,
replaces the SAD Computation module, and uses a quarter-width datapath with a strided output schedule
to reduce the area of the SAD Summation and SAD Comparator modules.

#figure(
  include "diagrams/updates1.typ",
  caption: [Block diagram for the motion estimation design.],
)

= Synthesis Results

Below is a table of the performance of the design on common resolutions and framerates.

#figure(
  table(
    columns: 5,
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Resolution*], [*Frame Rate*], [*Macroblock Count*], [*Clock Frequency*], [*Bandwidth*],
    ),
    [1920x1080], [30 Hz], [8100], [151.6 MHz], [1.541 GB/s],
    [1920x1080], [60 Hz], [8100], [303.3 MHz], [3.081 GB/s],
    [3840x2160], [30 Hz], [32400], [606.5 MHz], [6.162 GB/s],
    [3840x2160], [60 Hz], [32400], [1213.1 MHz], [12.325 GB/s]
  ),
  caption: [Performance of the design at different resolutions and frame rates.]
)

The significant architectural changes that I made following report 1 significantly improved the synthesis
results. Below is a comparison of my different designs to the reference at 3840x2160, 30 Hz. Design A
is a direct reparameterization of the reference for a 32x32 search window and a maximum block size of 16x16.
Design B is the design that I used in report 1. Design C is my final design described above. I do not have SRAM
area estimates for designs A and B because of the routability and bit-density concerns described in the
architecture section. SRAM area in design C is estimated using a bit density of 0.216 $mu"m"^2$ per bit.

// NOTE: NAND2 is 0.207360um^2

#figure(
  table(
    columns: 6,
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Metric*], [*Unit*], [*Design A*], [*Design B*], [*Design C*], [*Reference*], 
    ),
    [Process], [], [TSMC16], [TSMC16], [TSMC16], [TSMC32],
    [Gate Count], [k], [], [], [199], [2878],
    [Clock Frequency], [MHz], [136], [272], [607], [282],
    [Total Logic Area], [$mu"m"^2$], [99473], [53470], [31921], [],
    [Total SRAM Area], [$mu"m"^2$], [], [], [9496], [],
    [Total Cell Area], [$mu"m"^2$], [], [], [41417], []
  ),
  caption: [Comparison between my designs and the reference (3840x2160\@30fps).]
)

My modified design has a gate count that is 14.5 times smaller than the reference. The gate count
estimate for Design C and the reference is normalized to the area of a NAND2 gate in TSMC16
and TSMC32 respectively. This difference is therefore mostly independent of process improvements.
Reducing the size of the search window cut the width of the datapath in half. My architecture change
cut the throughput by four (another 4x savings). The remaining 1.8x savings comes from the removal of
the 32x32 and 64x64 summation stages and the improved SRAM bit density of the folded SRAMs.

The final design that was put through APR used a clock frequency of 800 MHz as specified in the guidelines
for the report. Clock frequencies of up to 1.2 GHz were tested (3840x2160, 60 Hz). The design met timing
even at that high clock frequency.

= DFT and Formality

The design has been run through scan chain insertion, achieving 99.98% test coverage. To achieve this
a `DFT_BYPASS` signal had to be added to the SRAMs. This signal allows TetraMAX to bypass the black-boxed
SRAMs and test downstream logic. The full results are below:

#figure(
  table(
    columns: (auto, auto),
    align: (left, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Fault Class*], [*\# Faults*]
    ),
    [Detected], [422,911],
    [Possibly detected], [0],
    [Undetectable], [1,648],
    [ATPG untestable], [11],
    [Not detected], [84],
    table.hline(stroke: 1pt + luma(120)),
    [*Total faults*], [*424,654*],
    [*Test coverage*], [*99.98%*],
    [*Fault coverage*], [*99.59%*],
  ),
  caption: [ATPG fault coverage summary.],
)

I ran the design through formality to verify that clock gating and DFT insertion did not cause any
problems with the design. The passing results are below.

#figure(
  table(
    columns: (auto,) * 9,
    align: (left, right, right, right, right, right, right, right, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Matched Compare Points*], [*BBPin*], [*Loop*], [*BBNet*], [*Cut*], [*Port*], [*DFF*], [*LAT*], [*Total*]
    ),
    [Passing (equivalent)], [398], [0], [0], [0], [125], [10,670], [0], [*11,193*],
    [Failing (not equivalent)], [0], [0], [0], [0], [0], [0], [0], [*0*],
  ),
  caption: [Equivalence checking matched compare points summary.],
)

#pagebreak()

= APR Results

The high throughput and bandwidth requirements for my motion estimation core require a high-speed DRAM interface.
Naively connecting my design directly to IO pads is infeasible due to the high pin count. I therefore omitted
the IO ring and ran the 800 MHz synthesized design through APR as a block-level design. I generated LEF files for
the different SRAMs in the design using a python script, and placed them as hard-macros manually in my floorplanning
flow.

#figure(
  image("images/routed.png", width: 70%),
  caption: [Screenshot of the routed design.]
)

Congestion in the design is manageable. There are a couple of routing hotspots that ICC2 appears to have
resolved correctly in the routing phase.

#figure(
  table(
    columns: (auto, auto),
    align: (left, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Overflow Range*], [*\# GCells*]
    ),
    [5.00 – 6.00], [1],
    [4.00 – 5.00], [3],
    [3.00 – 4.00], [12],
    [2.00 – 3.00], [168],
    [1.00 – 2.00], [1907],
    [0.00 – 1.00], [47726],
    [−48.00 – 0.00], [665180],
  ),
  caption: [Routing congestion overflow distribution.],
)

To run IR drop analysis, I had to insert virtual pads into the design as my design lacked an IO ring.
The tool found that the IR drop across the core was manageable (around 8-9 mV).

#figure(
  table(
    columns: (auto, auto, auto, auto),
    align: (left, right, right, center),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Net*],
      [*Max IR Drop*],
      [*Location (x, y)*],
      [*Layer*],
    ),
    [VDD], [8.049 mV], [(173.950, 164.400)], [M1],
    [VSS], [8.897 mV], [(188.800, 151.152)], [M1],
  ),
  caption: [Maximum IR drop per power net.]
)

At 800 MHz, the critical path was identified by Synopsys PrimeTime to be this path in the comparator module.
The path is pictured below. It is worth noting that the critical path identified by the tool is mostly dependent
on the sizing of the cells that DesignCompiler chose for that path. Beyond a frequency of 1.2 GHz, DesignCompiler
has to start significantly increasing the size of cells on many paths in the design to meet timing.
The longest paths in the design are the reduction trees in the comparator modules and the adder trees in the
PE modules. If I wanted to push clock frequency further, I would have to add intermediate pipeline stages to
those paths.

#figure(
  image("images/critical_path.png", width: 63%),
  caption: [Screenshot of the critical path identified by PrimeTime.]
)

A summary of the worst-case timing paths with 5% derates reported by PrimeTime is below. The design meets
timing for setup and hold across all path groups. The design has no combinational paths from input to output.

#figure(
  table(
    columns: (auto, auto, auto),
    align: (left, left, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Group*],
      [*Type*],
      [*Slack*],
    ),
    [`reg2reg`], [Setup], [0.03],
    [`inputs`],  [Setup], [0.26],
    [`output`],  [Setup], [0.92],
    [`reg2reg`], [Hold],  [0.01],
    [`inputs`],  [Hold],  [0.02],
    [`output`],  [Hold],  [0.11],
  ),
  caption: [Summary of the worst-case timing paths with derates reported by PrimeTime.]
)

A SAIF file generated from random stimulus was provided to PrimeTime. The following power report was
produced:

#figure(
  table(
    columns: (auto, auto, auto),
    align: (left, right, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Group*],
      [*Power (mW)*],
      [*Share*],
    ),
    [`combinational`], [20.9],    [40.88%],
    [`clock_network`], [21.4],    [41.74%],
    [`register`],      [8.668],   [16.93%],
    [`black_box`],     [0.230],   [0.45%],
    [*Total*],         [*51.2*],  [*100.00%*],
  ),
  caption: [Power report results generated by PrimeTime.]
)

The clock gating effectiveness was 31.8%:

#figure(
  table(
    columns: (auto, auto, auto),
    align: (left, right, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Toggle Savings*],
      [*Registers*],
      [*Share*],
    ),
    [100%],        [0],     [0.0%],
    [80% -- 100%], [2259],  [21.2%],
    [60% -- 80%],  [1885],  [17.7%],
    [40% -- 60%],  [24],    [0.2%],
    [20% -- 40%],  [25],    [0.2%],
    [0% -- 20%],   [5134],  [48.1%],
    [0%],          [1345],  [12.6%],
    table.footer(
      [*Avg. Gating Efficiency*],
      table.cell(colspan: 2)[*31.8%*],
    ),
  ),
  caption: [Clock gating effectiveness report generated by PrimeTime.]
)

The si_analysis reports found no errors.

```
Information: report_si_bottleneck found zero net to report. (XTALK-019)
```

= Verification

There is no rounding or truncation anywhere in the motion estimation datapath. Additionally,
because we are using the full-search algorithm, the motion vector produced by the design is always
guaranteed to be the minimum motion vector over the search window. Our verification doesn't deal
with evaluating the encoding efficiency; this is a property of the full search algorithm itself
and not of our implementation. The objective of our verification is to ensure the logical
correctness of our implementation. The design is verified against a golden model which outputs all
of the minimum SAD values in the current and reference frames.

The design was verified using a bottom-up approach with a series of module-level and functional tests.
All tests are implemented in the SVUnit testing framework. In the functional test, current and
reference frames are entirely random and therefore are not representative of real video.
All tests are self-checking, and compare results against a software golden model written in SV.

1. `fs_pe_unit_test.sv` - Tests the PE module by streaming random search window pixel data.
2. `fs_computer_unit_test.sv` - Tests the computation module by streaming random pixel data.
3. `fs_quarter_comparator_unit_test.sv` - Tests the comparator module with random SAD data.
4. `fs_combiner_unit_test.sv` - Tests the combiner module by streaming random SAD data.
5. `fs_control_unit_test.sv` - Tests control unit on random CB and RB frames.
6. `me_top_unit_test.sv` - Tests the top module on random CB and RB frames.

The module-level tests are designed to target extremes. This includes min and max edge cases
for the computer testbench as well as timing and tie-breaking edge cases for the comparator
testbench. A "typical" test is present in all testbenches that exercises the design with random
input data. Each testbench also has a "typical_stall" test that verifies behavior with frequent,
random stall assertion.

At the top level, the "typical" test runs for 64 randomized blocks. A complete
test suite will run the design through 320 candidate blocks, testing the datapath as well as control
signaling including stall and clear.

#figure(
  image("images/pe_output.png", width: 100%),
  caption: [Output of the PE test. SAD values are accumulated in the PEs and one row is output every 4 cycles at the
  same time that clear is asserted.]
)

#figure(
  image("images/control_output_crop.png", width: 100%),
  caption: [Output of the control test. Frame data is streamed into the module while motion vectors are updated
  incrementally in the comparator registers. Output is checked when valid is asserted.]
)

The SVUnit logs from a complete, passing verification run are below.

```
INFO:  [0][fs_combiner_ut]: RUNNING
INFO:  [0][fs_combiner_ut]: typical::RUNNING
INFO:  [31295][fs_combiner_ut]: typical::PASSED
INFO:  [31295][fs_combiner_ut]: typical_stall::RUNNING
INFO:  [70395][fs_combiner_ut]: typical_stall::PASSED
INFO:  [70395][fs_computer_ut]: RUNNING
INFO:  [70395][fs_computer_ut]: max_sad::RUNNING
INFO:  [72015][fs_computer_ut]: max_sad::PASSED
INFO:  [72015][fs_computer_ut]: min_sad::RUNNING
INFO:  [73635][fs_computer_ut]: min_sad::PASSED
INFO:  [73635][fs_computer_ut]: typical::RUNNING
INFO:  [76815][fs_computer_ut]: typical::PASSED
INFO:  [76815][fs_computer_ut]: typical_stall::RUNNING
INFO:  [83095][fs_computer_ut]: typical_stall::PASSED
INFO:  [83095][fs_control_ut]: RUNNING
INFO:  [83095][fs_control_ut]: typical_stall::RUNNING
[TEST] === Starting Iteration 0 (32 blocks, max_stall=10) ===
[TEST] === Starting Iteration 1 (32 blocks, max_stall=10) ===
INFO:  [2494225][fs_control_ut]: typical_stall::PASSED
INFO:  [2494225][fs_control_ut]: typical::RUNNING
[TEST] === Starting Iteration 0 (32 blocks, max_stall=0) ===
[TEST] === Starting Iteration 1 (32 blocks, max_stall=0) ===
INFO:  [2897125][fs_control_ut]: typical::PASSED
INFO:  [2897125][fs_pe_ut]: RUNNING
INFO:  [2897125][fs_pe_ut]: typical::RUNNING
INFO:  [2899725][fs_pe_ut]: typical::PASSED
INFO:  [2899725][fs_pe_ut]: typical_stall::RUNNING
INFO:  [2904905][fs_pe_ut]: typical_stall::PASSED
INFO:  [2904905][fs_quarter_comparator_ut]: RUNNING
INFO:  [2904905][fs_quarter_comparator_ut]: min_at_corners_and_subcycles::RUNNING
INFO:  [2955165][fs_quarter_comparator_ut]: min_at_corners_and_subcycles::PASSED
INFO:  [2955165][fs_quarter_comparator_ut]: tie_breaking::RUNNING
INFO:  [2958325][fs_quarter_comparator_ut]: tie_breaking::PASSED
INFO:  [2958325][fs_quarter_comparator_ut]: typical_back_to_back::RUNNING
INFO:  [2964595][fs_quarter_comparator_ut]: typical_back_to_back::PASSED
INFO:  [2964595][fs_quarter_comparator_ut]: typical_stall::RUNNING
INFO:  [2977105][fs_quarter_comparator_ut]: typical_stall::PASSED
INFO:  [2977105][me_top_ut]: RUNNING
INFO:  [2977105][me_top_ut]: typical_stall::RUNNING
[TEST] === Starting Iteration 0 (32 blocks, max_stall=10, subcycle_stall=0) ===
[TEST] === Starting Iteration 1 (32 blocks, max_stall=10, subcycle_stall=0) ===
INFO:  [5398195][me_top_ut]: typical_stall::PASSED
INFO:  [5398195][me_top_ut]: subcycle_stall::RUNNING
[TEST] === Starting Iteration 0 (32 blocks, max_stall=10, subcycle_stall=1) ===
[TEST] === Starting Iteration 1 (32 blocks, max_stall=10, subcycle_stall=1) ===
INFO:  [7805495][me_top_ut]: subcycle_stall::PASSED
INFO:  [7805495][me_top_ut]: typical::RUNNING
[TEST] === Starting Iteration 0 (32 blocks, max_stall=0, subcycle_stall=0) ===
[TEST] === Starting Iteration 1 (32 blocks, max_stall=0, subcycle_stall=0) ===
INFO:  [8208475][me_top_ut]: typical::PASSED
INFO:  [8208475][fs_combiner_ut]: PASSED (2 of 2 tests passing)
INFO:  [8208475][fs_computer_ut]: PASSED (4 of 4 tests passing)
INFO:  [8208475][fs_control_ut]: PASSED (2 of 2 tests passing)
INFO:  [8208475][fs_pe_ut]: PASSED (2 of 2 tests passing)
INFO:  [8208475][fs_quarter_comparator_ut]: PASSED (4 of 4 tests passing)
INFO:  [8208475][me_top_ut]: PASSED (3 of 3 tests passing)
```

#pagebreak()

= Conclusions

In this project, I designed a hardware accelerator core for H.264 motion estimation. Using @key as a
reference, I developed a modified architecture for motion estimation, then synthesized it on TSMC16
and ran it through the physical design flow. A summary of my final results is below:

#figure(
  table(
    columns: (auto, auto, auto, auto),
    align: (left, center, right, right),
    inset: 6pt,
    stroke: 0.5pt + luma(200),
    fill: (_, y) => if y == 0 { luma(235) },
    table.header(
      [*Metrics*], [*Unit*], [*Reference Design*], [*Design C*]
    ),
    [Process], [--], [TSMC32], [TSMC16],
    [Standard / Search Window], [--], [H.265 / 64×64], [H.264 / 32×32],
    [Gate Count (NAND2 eq.)], [k], [2,878], [199],
    [Clock Frequency (APR)], [MHz], [282], [800 (up to 1,200)],
    [Total Cell Area (Logic + SRAM)], [$mu"m"^2$], [--], [41,417],
    [Total Power (at 800 MHz)], [mW], [--], [51.2],
    [Clock Gating Efficiency], [%], [--], [31.8],
    [Max IR Drop (VDD / VSS)], [mV], [--], [8.049 / 8.897],
    [Worst-Case Setup / Hold Slack], [ns], [--], [0.03 / 0.01],
    [ATPG Test Coverage], [%], [--], [99.98],
    [Formality Equivalence], [pts], [--], [11,193 / 11,193],
  ),
  caption: [Summary of final design results compared to the reference design.],
)

This has been a very challenging project. The motion estimation algorithm itself is not incredibly
complex, but the scale that I chose to work at turned out to be very ambitious. Performing full search
on 4K, 30 Hz video is incredibly computationally expensive. Making this manageable for APR took a lot
of significant architecture work. Additionally, it was very difficult to get the SRAMs to work in the
design. Between creating logical models for simulation, the black-box LIB file for synthesis, the logical
model for DFT and Formality, and the LEF file placement and routing, there were a lot of challenges that
I had to overcome that were not addressed in the lab.

#bibliography("works.bib", title: "References")

#pagebreak()

= Appendix: Tool Results and Reports

#show raw.where(block: true): set text(size: 9pt)

== Synthesis

=== QOR

```
  Timing Path Group 'reg2reg'
  -----------------------------------
  Levels of Logic:            25.0000
  Critical Path Length:        1.0773
  Critical Path Slack:         0.0850
  Critical Path Clk Period:    1.2500
  Total Negative Slack:        0.0000
  No. of Violating Paths:      0.0000
  Worst Hold Violation:        0.0000
  Total Hold Violation:        0.0000
  No. of Hold Violations:      0.0000
  -----------------------------------


  Cell Count
  -----------------------------------
  Hierarchical Cell Count:        310
  Hierarchical Port Count:      15970
  Leaf Cell Count:              57194
  Buf/Inv Cell Count:            7199
  Buf Cell Count:                  54
  Inv Cell Count:                7145
  CT Buf/Inv Cell Count:            0
  Combinational Cell Count:     46356
  Sequential Cell Count:        10838
  Macro Count:                      3
  -----------------------------------


  Area
  -----------------------------------
  Combinational Area:      20251.8668
  Noncombinational Area:   11668.7696
  Buf/Inv Area:             1124.5652
  Total Buffer Area:          12.0787
  Total Inverter Area:      1112.4865
  Macro/Black Box Area:     9496.0000
  Net Area:                    0.0000
  -----------------------------------
  Cell Area:               41416.6364
  Design Area:             41416.6364
```

#pagebreak()

=== Constraint Report

Only the max-area constraint fails. This is an optimization target and not an actual failure.

```
****************************************
Report : constraint
        -all_violators
Design : me_top
Version: U-2022.12-SP5
Date   : Wed Dec  2 17:05:44 2026
****************************************


   max_area

                             Required        Actual
   Design                      Area           Area           Slack
   -----------------------------------------------------------------
   me_top                   41000.0000     41416.6367     -416.6367 (VIOLATED)


1
```

=== DFT

```
 -----------------------------------------------
 fault class                     code   #faults
 ------------------------------  ----  ---------
 Detected                         DT     422911
 Possibly detected                PT          0
 Undetectable                     UD       1648
 ATPG untestable                  AU         11
 Not detected                     ND         84
 -----------------------------------------------
 total faults                            424654
 test coverage                            99.98%
 fault coverage                           99.59%
 -----------------------------------------------
            Pattern Summary Report
 -----------------------------------------------
 #internal patterns                         737
     #basic_scan patterns                   737
 -----------------------------------------------
            CPU Usage Summary Report
 -----------------------------------------------
 Total CPU time                           24.85
 -----------------------------------------------
```

#pagebreak()

=== Formality

```
********************************* Verification Results *********************************
Verification SUCCEEDED
   ATTENTION: synopsys_auto_setup mode was enabled.
              See Synopsys Auto Setup Summary for details.
----------------------------------------------------------
 Reference design: r:/WORK/me_top
 Implementation design: i:/WORK/me_top
 11193 Passing compare points
----------------------------------------------------------------------------------------
Matched Compare Points     BBPin    Loop   BBNet     Cut    Port     DFF     LAT   TOTAL
----------------------------------------------------------------------------------------
Passing (equivalent)         398       0       0       0     125   10670       0   11193
Failing (not equivalent)       0       0       0       0       0       0       0       0
****************************************************************************************
```

== APR

=== QOR

```
Scenario           'default'
Timing Path Group  'reg2reg'
----------------------------------------
Levels of Logic:                     71
Critical Path Length:              1.02
Critical Path Slack:               0.08
Critical Path Clk Period:          1.25
Total Negative Slack:              0.00
No. of Violating Paths:               0
Worst Hold Violation:              0.00
Total Hold Violation:              0.00
No. of Hold Violations:               0
----------------------------------------


Cell Count
----------------------------------------
Hierarchical Cell Count:            310
Hierarchical Port Count:          32615
Leaf Cell Count:                  54338
Buf/Inv Cell Count:                5539
Buf Cell Count:                    1278
Inv Cell Count:                    4261
CT Buf/Inv Cell Count:                0
Combinational Cell Count:         43500
   Single-bit Isolation Cell Count:                        0
   Multi-bit Isolation Cell Count:                         0
   Isolation Cell Banking Ratio:                           0.00%
   Single-bit Level Shifter Cell Count:                    0
   Multi-bit Level Shifter Cell Count:                     0
   Level Shifter Cell Banking Ratio:                       0.00%
   Single-bit ELS Cell Count:                              0
   Multi-bit ELS Cell Count:                               0
   ELS Cell Banking Ratio:                                 0.00%
Sequential Cell Count:            10838
   Integrated Clock-Gating Cell Count:                     165
   Sequential Macro Cell Count:                            3
   Single-bit Sequential Cell Count:                       10670
   Multi-bit Sequential Cell Count:                        0
   Sequential Cell Banking Ratio:                          0.00%
   BitsPerflop:                                            1.00
Macro Count:                          3
----------------------------------------


Area
----------------------------------------
Combinational Area:            20137.46
Noncombinational Area:         11678.26
Buf/Inv Area:                   1101.91
Total Buffer Area:               390.25
Total Inverter Area:             711.66
Macro/Black Box Area:           9496.05
Net Area:                             0
Net XLength:                  353520.64
Net YLength:                  342881.26
----------------------------------------
Cell Area (netlist):                          41311.76
Cell Area (netlist and physical only):        73102.80
Net Length:                   696401.90
```

=== IR Drop

```
Pad (70.792 4.258) on Layer M8 Supplies 3.577 mA Current
Pad (143.584 4.258) on Layer M8 Supplies 4.094 mA Current
Pad (216.376 4.258) on Layer M8 Supplies 4.741 mA Current
Pad (289.168 4.258) on Layer M8 Supplies 4.061 mA Current
Pad (359.460 67.795) on Layer M9 Supplies 3.996 mA Current
Pad (359.460 132.582) on Layer M9 Supplies 4.330 mA Current
Pad (359.460 197.370) on Layer M9 Supplies 4.140 mA Current
Pad (359.460 262.157) on Layer M9 Supplies 3.591 mA Current
Pad (289.168 325.694) on Layer M8 Supplies 3.832 mA Current
Pad (216.376 325.694) on Layer M8 Supplies 4.535 mA Current
Pad (143.584 325.694) on Layer M8 Supplies 3.889 mA Current
Pad (70.792 325.694) on Layer M8 Supplies 3.356 mA Current
Pad (0.500 262.157) on Layer M9 Supplies 3.712 mA Current
Pad (0.500 197.370) on Layer M9 Supplies 3.916 mA Current
Pad (0.500 132.582) on Layer M9 Supplies 3.998 mA Current
Pad (0.500 67.795) on Layer M9 Supplies 4.231 mA Current
Maximum IR Drop for Net VSS: 8.897 mV at (188.800 151.152) on layer M1

Pad (74.992 8.758) on Layer M8 Supplies 3.645 mA Current
Pad (144.984 8.758) on Layer M8 Supplies 5.092 mA Current
Pad (214.976 8.758) on Layer M8 Supplies 4.160 mA Current
Pad (284.968 8.758) on Layer M8 Supplies 3.369 mA Current
Pad (352.460 70.495) on Layer M9 Supplies 3.804 mA Current
Pad (352.460 133.482) on Layer M9 Supplies 4.589 mA Current
Pad (352.460 196.470) on Layer M9 Supplies 4.954 mA Current
Pad (352.460 259.457) on Layer M9 Supplies 3.773 mA Current
Pad (284.968 321.194) on Layer M8 Supplies 2.963 mA Current
Pad (214.976 321.194) on Layer M8 Supplies 3.905 mA Current
Pad (144.984 321.194) on Layer M8 Supplies 4.737 mA Current
Pad (74.992 321.194) on Layer M8 Supplies 3.127 mA Current
Pad (7.500 259.457) on Layer M9 Supplies 3.556 mA Current
Pad (7.500 196.470) on Layer M9 Supplies 4.555 mA Current
Pad (7.500 133.482) on Layer M9 Supplies 4.373 mA Current
Pad (7.500 70.495) on Layer M9 Supplies 3.397 mA Current
Maximum IR Drop for Net VDD: 8.049 mV at (173.950 164.400) on layer M1
```

#pagebreak()

== Signoff

=== Timing

```
  Startpoint: control/computer/sad_4x4_q_reg_1__0__1_
               (rising edge-triggered flip-flop clocked by clk)
  Endpoint: control/comparator_4x4_1__comparator/clk_gate_result_col_q_reg/latch
               (rising clock gating-check end-point clocked by clk)
  Last common pin: cts_inv_307810773/ZN
  Path Group: reg2reg
  Path Type: max
  Max Data Paths Derating Factor  : 1.05(cell)  1.10(net)
  Min Clock Paths Derating Factor : 0.90(cell)  0.95(net)
  Max Clock Paths Derating Factor : 1.05(cell)  1.10(net)

  ...

  slack (MET)             0.03
```

=== Power

```
                        Internal  Switching  Leakage    Total
Power Group             Power     Power      Power      Power   (     %)  Attrs
--------------------------------------------------------------------------------
clock_network              0.0171 4.285e-03 4.141e-06    0.0214 (41.74%)  i
register                5.896e-03 2.735e-03 3.741e-05 8.668e-03 (16.93%)
combinational           8.860e-03    0.0120 5.746e-05    0.0209 (40.88%)
sequential                 0.0000    0.0000    0.0000    0.0000 ( 0.00%)
memory                     0.0000    0.0000    0.0000    0.0000 ( 0.00%)
io_pad                     0.0000    0.0000    0.0000    0.0000 ( 0.00%)
black_box                  0.0000 1.933e-04 3.740e-05 2.307e-04 ( 0.45%)

  Net Switching Power  =    0.0192   (37.55%)
  Cell Internal Power  =    0.0318   (62.18%)
  Cell Leakage Power   = 1.364e-04   ( 0.27%)
                         ---------
Total Power            =    0.0512  (100.00%)
```

=== Clock Gating

```
------------------------------------------------------------------------------------
Clock: clk
  + Clock Toggle Rate: 1.59998
  + Number of Registers: 10672
      + Number of Un-gated Registers: 1345 (12.6 %)
      + Number of Gated Registers: 9327 (87.4 %)
  + Number of Clock Gates: 165
  + Max Number of Clock Gate Stage: 1
  + Average Clock Toggle Rate at Registers: 1.09039
  + Average Register Gating Efficiency (savings with respect to root clock): 31.8%
------------------------------------------------------------------------------------
Toggle Savings                       Number of       % of
Distribution                         Registers       Registers
---------------------------------------------------------------------------
100%                                 0               0.0%
80% - 100%                           2259            21.2%
60% - 80%                            1885            17.7%
40% - 60%                            24              0.2%
20% - 40%                            25              0.2%
0% - 20%                             5134            48.1%
0%                                   1345            12.6%
------------------------------------------------------------------------------------
```

