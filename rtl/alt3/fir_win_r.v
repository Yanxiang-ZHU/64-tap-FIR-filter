// fir_win_r.v
// The shift-register window with the selected group registered on its way
// out, so the multiplier array sees clean data one cycle after gidx. This is
// the window inside fir_core32. Works for any P: samples live at p + P*gidx.
module fir_win_r #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire clk,
    input  wire rstn,
    input  wire we,
    input  wire signed [15:0] din,
    input  wire [2:0] gidx,
    output reg  signed [P*16-1:0] xg
);

    localparam integer NW = P * K;
    reg signed [15:0] xh [0:NW-1];
    integer i, p, idx;
    reg [P*16-1:0] xg_nx;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            for (i = 0; i < NW; i = i+1) 
                xh[i] <= 16'sd0;
        end else if (we) begin
            for (i = NW-1; i > 0; i = i-1) 
                xh[i] <= xh[i-1];
            xh[0] <= din;
        end
    end

    
    always @(*) begin
        for (p = 0; p < P; p = p+1) begin
            idx = p + P * gidx;
            if (we && (idx == 0))
                xg_nx[p*16 +: 16] = din;
            else if (we)
                xg_nx[p*16 +: 16] = xh[idx-1];
            else
                xg_nx[p*16 +: 16] = xh[idx];
        end
    end


    always @(posedge clk or negedge rstn) begin
        if (!rstn) xg <= {P*16{1'b0}};
        else xg <= xg_nx;
    end
endmodule
