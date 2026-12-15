// fir_cmem_r.v
// The flat coefficient array with the group registered on its way out, one
// cycle behind gidx to match fir_win_r. This is the coefficient memory inside
// fir_core32.
module fir_cmem_r #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire clk,
    input  wire we,
    input  wire [5:0] waddr,
    input  wire signed [15:0] wdata,
    input  wire [2:0] gidx,
    output reg  signed [P*16-1:0]  cg
);
    localparam integer NW = P * K;
    reg signed [15:0] mem [0:NW-1];
    reg [P*16-1:0] cg_nx;
    integer p;

    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
    end

    
    always @(*) begin
        for (p = 0; p < P; p = p + 1)
            cg_nx[p*16 +: 16] = mem[p + P * gidx];
    end


    always @(posedge clk) begin
        cg <= cg_nx;
    end

endmodule
