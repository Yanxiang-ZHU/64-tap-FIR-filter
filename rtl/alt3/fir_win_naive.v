// fir_win_naive.v
// The window as a plain shift register: every accept moves all P*K samples.
// Comparison piece for the banked fir_win. Note the module name: it is a
// drop-in replacement, so never compile this together with fir_win.v.
module fir_win #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire clk,
    input  wire rstn,
    input  wire we,
    input  wire signed [15:0] din,
    input  wire [2:0] gidx,
    output wire signed [P*16-1:0] xg
);
    localparam integer NW = P*K;
    reg signed [15:0] xh [0:NW-1];
    integer i;
    reg [P*16-1:0] xg_r;
    integer p, idx;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            for (i = 0; i < NW; i = i + 1) xh[i] <= 16'sd0;
        end else if (we) begin
            for (i = NW-1; i > 0; i = i - 1) xh[i] <= xh[i-1];
            xh[0] <= din;
        end
    end
    
    always @(*) begin
        for (p = 0; p < P; p = p + 1) begin
            idx = p + P * gidx;
            if (we && (idx == 0))
                xg_r[p*16 +: 16] = din;
            else if (we)
                xg_r[p*16 +: 16] = xh[idx-1];
            else
                xg_r[p*16 +: 16] = xh[idx];
        end
    end

    
    assign xg = xg_r;
endmodule
