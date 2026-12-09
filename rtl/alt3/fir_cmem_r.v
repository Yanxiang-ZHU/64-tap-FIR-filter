// This block stores coefficients in natural address order and registers each requested
// group at its output. The extra register adds one cycle of read latency.
module fir_cmem_r #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire                    clk,
    input  wire                    we,
    input  wire [5:0]              waddr,
    input  wire signed [15:0]      wdata,
    input  wire [2:0]              gidx,
    output reg  signed [P*16-1:0]  cg
);
    localparam integer NW = P * K;
    reg signed [15:0] mem [0:NW-1];
    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
    end
    reg [P*16-1:0] cg_nx;
    integer p;
    always @(*) begin
        for (p = 0; p < P; p = p + 1)
            cg_nx[p*16 +: 16] = mem[p + P * gidx];
    end
    always @(posedge clk) begin
        cg <= cg_nx;
    end
endmodule
