// fir_cmem_naive.v
// Coefficients in a flat array, coefficient k at mem[k], read combinationally.
// Comparison piece for the transposed fir_cmem. Same drop-in module name, so
// never compile this together with fir_cmem.v.
module fir_cmem #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire clk,
    input  wire we,
    input  wire [5:0] waddr,
    input  wire signed [15:0] wdata,
    input  wire [2:0] gidx,
    output wire signed [P*16-1:0] cg
);
    localparam integer NW = P * K;
    reg signed [15:0] mem [0:NW-1];
    reg [P*16-1:0] cg_r;
    integer p, idx;

    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
    end


    always @(*) begin
        for (p = 0; p < P; p = p + 1) begin
            idx = p + P * gidx;
            cg_r[p*16 +: 16] = mem[idx];
        end
    end

    assign cg = cg_r;
endmodule
