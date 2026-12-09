// This block stores coefficients in a flat array and returns the requested group. It
// provides a simple comparison with the banked implementation.
module fir_cmem #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire                    clk,
    input  wire                    we,
    input  wire [5:0]              waddr,
    input  wire signed [15:0]      wdata,
    input  wire [2:0]              gidx,
    output wire signed [P*16-1:0]  cg
);
    localparam integer NW = P * K;
    reg signed [15:0] mem [0:NW-1];
    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
    end
    reg [P*16-1:0] cg_r;
    integer p, idx;
    always @(*) begin
        for (p = 0; p < P; p = p + 1) begin
            idx = p + P * gidx;
            cg_r[p*16 +: 16] = mem[idx];
        end
    end
    assign cg = cg_r;
endmodule
