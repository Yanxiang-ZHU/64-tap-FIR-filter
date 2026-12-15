/*
 * fir_core.v
 * The baseline P=8 core that Report 1 built. Same shape as fir_core32: FIFO,
 * a hold register, then the P=8 window and coefficient memory feeding the
 * two-stage fir_alu. gcnt walks the K groups of the current sample, and a new
 * sample can only enter at gcnt==0.
 */

module fir_core #(
    parameter integer P = 8,
    parameter integer K = 8,
    parameter integer PW = 20,
    parameter integer ACCW = 32,
    parameter integer FAW  = 3
)(
    input  wire rstn,
    input  wire clk1,
    input  wire clk2,
    input  wire signed [15:0] din,
    input  wire din_valid,
    input  wire signed [15:0] cin,
    input  wire [5:0] caddr,
    input  wire cload,
    output wire signed [15:0] dout,
    output wire dout_valid
);
    reg  [2:0] gcnt;
    wire smp_accept;
    wire advance;
    wire alu_start;
    wire alu_last;
    reg  signed [15:0] hold;
    reg hold_v;
    wire hold_pop;
    localparam [2:0] KLAST = K[2:0] - 3'd1;
    wire signed [P*16-1:0] xg;
    wire signed [P*16-1:0] cg;
    wire signed [ACCW-1:0] acc_dbg;
    wire signed [15:0] sx_dout;
    wire sx_empty;
    wire sx_full;
    fir_sync #(.DW(16),
        .AW(FAW)) u_sync (
        .rstn  (rstn),
        .clk_w (clk1),
        .clk_r (clk2),
        .we    (din_valid),
        .wdata (din),
        .re    (hold_pop),
        .rdata (sx_dout),
        .empty (sx_empty),
        .full  (sx_full)
    );
    // hold is the prefetch: pull a sample whenever it is empty so the window
    // never waits on the FIFO
    assign smp_accept = (gcnt == 3'd0) && hold_v;
    assign advance    = (gcnt != 3'd0) || smp_accept;
    assign hold_pop   = !hold_v && !sx_empty;
    always @(posedge clk2 or negedge rstn) begin
        if (!rstn) begin
            hold   <= 16'sd0;
            hold_v <= 1'b0;
        end else begin
            if (hold_pop) begin
                hold   <= sx_dout;
                hold_v <= 1'b1;
            end
            if (smp_accept && !hold_pop) hold_v <= 1'b0;
        end
    end
    always @(posedge clk2 or negedge rstn) begin
        if (!rstn) begin
            gcnt <= 3'd0;
        end else if (smp_accept) begin
            gcnt <= (K == 1) ? 3'd0 : 3'd1;
        end else if (advance) begin
            gcnt <= (gcnt == KLAST) ? 3'd0 : gcnt + 3'd1;
        end
    end
    assign alu_start = smp_accept;
    assign alu_last  = advance && (gcnt == KLAST);
    fir_win #(.P(P),
        .K(K)) u_win (
        .clk  (clk2),
        .rstn (rstn),
        .we   (smp_accept),
        .din  (hold),
        .gidx (gcnt),
        .xg   (xg)
    );
    fir_cmem #(.P(P),
        .K(K)) u_cmem (
        .clk   (clk2),
        .we    (cload),
        .waddr (caddr),
        .wdata (cin),
        .gidx  (gcnt),
        .cg    (cg)
    );
    fir_alu #(.P(P),
        .PW(PW),
        .ACCW(ACCW)) u_alu (
        .clk     (clk2),
        .rstn    (rstn),
        .start   (alu_start),
        .last    (alu_last),
        .xg      (xg),
        .cg      (cg),
        .acc_o   (acc_dbg),
        .y       (dout),
        .y_valid (dout_valid)
    );
endmodule
