// This block stores the FIR coefficients in banks and returns one coefficient group
// each cycle. The address mapping lets each multiplier read from its own bank.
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
    reg signed [15:0] mem [0:P-1][0:K-1];
    wire [2:0] wbank = waddr[2:0];
    wire [2:0] went  = waddr[5:3];
    always @(posedge clk) begin
        if (we) mem[wbank][went] <= wdata;
    end
    reg [P*16-1:0] cg_r;
    integer p;
    always @(*) begin
        for (p = 0; p < P; p = p + 1)
            cg_r[p*16 +: 16] = mem[p][gidx];
    end
    assign cg = cg_r;
endmodule
