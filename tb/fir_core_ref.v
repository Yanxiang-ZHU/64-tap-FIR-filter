// This module models an N-tap FIR filter using fixed-point arithmetic. It provides
// reference outputs with the same rounding and saturation as the hardware.
module fir_core_ref #(
    parameter integer N = 64,
    parameter integer PW = 20
)(
    input wire rstn,
    input wire clk1,
    input wire clk2,
    input wire signed [15:0] din,
    input wire din_valid_in,
    input wire signed [15:0] cin,
    input wire [5:0] caddr,
    input wire cload,
    output reg signed [15:0] dout,
    output reg dout_valid
);
    localparam integer PSH = 30 - (PW - 2);
    localparam integer OSH = (PW - 2) - 9;
    reg signed [15:0] c [0:N-1];
    reg signed [15:0] x [0:N-1];
    reg signed [47:0] a;
    reg signed [47:0] y;
    reg signed [31:0] p;
    integer i;
    integer j;
    always @(posedge clk2) begin
        if (cload)
            c[caddr] <= cin;
    end
    always @(posedge clk1 or negedge rstn) begin
        if (!rstn) begin
            for (i = 0; i<N; i=i+1)
                x[i] = 16'sd0;
            dout <= 16'sd0;
            dout_valid <= 1'b0;
        end
        else begin
            dout_valid <= 1'b0;
            if (din_valid_in) begin
                for (i = N-1; i>0; i=i-1)
                    x[i] = x[i-1];
                x[0] = din;
                a = 48'sd0;
                for (j = 0; j<N; j=j+1) begin
                    p = x[j] * c[j];
                    if (PSH > 0)
                        a = a + ((p +(32'sd1<<<(PSH-1)))>>>PSH);
                    else
                        a = a + p;
                end
                y = (a+(48'sd1<<<(OSH-1)))>>>OSH;
                if (y > 48'sd32767)
                    dout <= 16'sd32767;
                else if (y < (-48'sd32768))
                    dout <= -16'sd32768;
                else
                    dout <= y[15:0];
                dout_valid <= 1'b1;
            end
        end
    end
endmodule
