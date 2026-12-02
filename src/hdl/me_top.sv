// me_top.sv
//
// Top module for the full search motion estimation system.
// Deserializes streamed rb_in (10 pels/cycle) and cb_in (4 pels/cycle) over
// the existing 4 subcycles. Requires fs_computer to gate rb_d[0] sampling on
// (subcycle_idx == 2'd0).
//

module me_top #(
    localparam int NUM_RB_ROWS   = me_pkg::WINDOW_SIZE + 7,
    localparam int RB_PELS       = me_pkg::WINDOW_SIZE + 7,
    localparam int RB_CHUNK_PELS = (RB_PELS + 3) / 4 // 10 pels/cycle for 39-pel row
) (
    input logic clk,
    input logic clear,
    input logic stall,

    // Subcycle index (0..3) driven by the wrapping module
    input logic [1:0] subcycle_idx,

    // Data is streamed into the block across the existing 4 subcycles:
    // - rb_in: 1/4 of the 39-pel reference row per subcycle
    // - cb_in: one 4-pel CB row per subcycle (quadrant 0..3 during input rows 0..3)
    input logic [RB_CHUNK_PELS-1:0][me_pkg::PEL_W-1:0] rb_in,
    input logic [3:0][me_pkg::PEL_W-1:0]               cb_in,

    // Valid output of the different comparators
    output logic result_4x4_valid[4],
    output logic result_4x8_valid[2],
    output logic result_8x4_valid[2],
    output logic result_8x8_valid,
    output logic result_16x8_valid,
    output logic result_16x16_valid,

    // Metadata IDs for combined SADs (if needed by top-level)
    output me_pkg::comb_sad_id_t result_16x8_id,
    output logic [1:0]           result_16x16_sb_idx,

    // Motion vector output of the different comparators
    output me_pkg::mv_t result_mv_4x4[4],
    output me_pkg::mv_t result_mv_4x8[2],
    output me_pkg::mv_t result_mv_8x4[2],
    output me_pkg::mv_t result_mv_8x8,
    output me_pkg::mv_t result_mv_16x8,
    output me_pkg::mv_t result_mv_16x16
);

    import me_pkg::*;

    // Ingress registers (_q) and next-state signals (_d)
    logic [RB_PELS-1:0][PEL_W-1:0] rb_ing_d, rb_ing_q;
    logic [3:0][PEL_W-1:0]         cb_buf_d[4][4], cb_buf_q[4][4];
    logic [RB_ROW_IDX_W-1:0]       in_row_idx_d, in_row_idx_q;
    logic [1:0]                    subcycle_idx_d, subcycle_idx_q;
    logic                          primed_d, primed_q;

    // Signals driven to fs_control
    logic [3:0][PEL_W-1:0]         cb_out[4];
    logic                          subcycle_stall;
    logic                          control_stall;

    always_comb begin
        // Default: hold current state
        rb_ing_d       = rb_ing_q;
        cb_buf_d       = cb_buf_q;
        in_row_idx_d   = in_row_idx_q;
        subcycle_idx_d = subcycle_idx_q;
        primed_d       = primed_q;

        if (!stall) begin
            subcycle_idx_d = subcycle_idx;

            if (subcycle_idx_q != subcycle_idx_d) begin
                // Capture current 10-pel chunk of rb_in
                for (int i = 0; i < RB_CHUNK_PELS; i++) begin
                    if (int'(subcycle_idx_d) * RB_CHUNK_PELS + i < RB_PELS) begin
                        rb_ing_d[int'(subcycle_idx_d) * RB_CHUNK_PELS + i] = rb_in[i];
                    end
                end

                // Capture CB quadrant 0..3 during input rows 0..3
                if (in_row_idx_q < RB_ROW_IDX_W'(4)) begin
                    cb_buf_d[in_row_idx_q[1:0]][subcycle_idx_d] = cb_in;
                end

                // Mark primed and advance input row index at end of subcycle 3
                if (subcycle_idx_d == 2'd3) begin
                    primed_d = 1'b1;

                    if (in_row_idx_q == RB_ROW_IDX_W'(NUM_RB_ROWS - 1)) begin
                        in_row_idx_d = '0;
                    end else begin
                        in_row_idx_d = in_row_idx_q + RB_ROW_IDX_W'(1);
                    end
                end
            end
        end

        // Present all 4 quadrants in parallel for the current subcycle
        for (int q = 0; q < 4; q++) begin
            cb_out[q] = cb_buf_q[q][subcycle_idx_d];
        end

        subcycle_stall = (subcycle_idx_q == subcycle_idx_d);
        control_stall  = stall || subcycle_stall || !primed_q;
    end

    always_ff @(posedge clk) begin
        if (clear) begin
            rb_ing_q       <= '0;
            cb_buf_q       <= '{default: '0};
            in_row_idx_q   <= '0;
            // Reset to 3 so subcycle_idx == 0 on the first active cycle is not treated as a stall
            subcycle_idx_q <= 2'd3;
            primed_q       <= 1'b0;
        end else begin
            rb_ing_q       <= rb_ing_d;
            cb_buf_q       <= cb_buf_d;
            in_row_idx_q   <= in_row_idx_d;
            subcycle_idx_q <= subcycle_idx_d;
            primed_q       <= primed_d;
        end
    end

    fs_control control (
        .stall            (control_stall),
        .rb               (rb_ing_q),
        .cb               (cb_out),
        .result_min_4x4   (),
        .result_min_4x8   (),
        .result_min_8x4   (),
        .result_min_8x8   (),
        .result_min_16x8  (),
        .result_min_16x16 (),
        .*
    );

endmodule
