/*
 * fir_alu_32mac.v
 * The compute block: one group of P taps per cycle. Every lane rounds its
 * 16x16 product to PW bits, the adder tree sums the lanes, acc_o carries the
 * sum across the K groups of a sample, and the last group emits y in Q7.9.
 * Needs ACCW >= PW+6 so the accumulated sum of K groups cannot overflow.
 */

`timescale 1ns/1ps

module fir_alu_32mac #(
	parameter integer P=32,
	parameter integer PW=20,
	parameter integer ACCW=32
)(
	input wire clk,
	input wire rstn,
	input wire start,
	input wire last,
	input wire signed [P*16-1:0] xg,
	input wire signed [P*16-1:0] cg,
	output reg signed [ACCW-1:0] acc_o,
	output reg signed [15:0] y,
	output reg y_valid
);

// Q2.30 product -> round -> Q2.18, Q7.9 output:
// PSH = 30-(PW-2) is the round shift, OSH = (PW-2)-9 the output shift,
// GW = PW+6 the width of one group sum before sign extension.
localparam integer PSH=30-(PW-2);
localparam integer OSH=(PW-2)-9;
localparam integer GW=PW+6;
localparam integer SX=(ACCW>GW)?(ACCW-GW):0;

wire signed [PW-1:0] prodw[0:P-1];
genvar g;
generate
for(g=0;g<P;g=g+1)
begin : mul
	wire signed [15:0] a=xg[g*16+:16];
	wire signed [15:0] b=cg[g*16+:16];
	wire signed [31:0] p=a*b;
	if(PSH>0)
	begin
		// round half up: add half an LSB before slicing the high half
		wire signed [31:0] r=p+(32'sd1<<<(PSH-1));
		assign prodw[g]=r[PW+PSH-1:PSH];
	end
	else
		assign prodw[g]=p[PW-1:0];
end
endgenerate

reg signed [PW-1:0] pm[0:P-1];
reg st1,lt1;
integer k;

always @(posedge clk or negedge rstn)
begin
	if(!rstn)
	begin
		st1<=0;
		lt1<=0;
		for(k=0;k<P;k=k+1)
			pm[k]<={PW{1'b0}};
	end
	else
	begin
		st1<=start;
		lt1<=last;
		for(k=0;k<P;k=k+1)
			pm[k]<=prodw[k];
	end
end

wire signed [PW+1:0] a1[0:15];
generate
for(g=0;g<16;g=g+1)
	assign a1[g]=pm[2*g]+pm[2*g+1];
endgenerate

wire signed [PW+2:0] a2[0:7];
generate
for(g=0;g<8;g=g+1)
	assign a2[g]=a1[2*g]+a1[2*g+1];
endgenerate

reg signed [PW+2:0] pr[0:7];
reg st2,lt2;

always @(posedge clk or negedge rstn)
begin
	if(!rstn)
	begin
		st2<=0;
		lt2<=0;
		for(k=0;k<8;k=k+1)
			pr[k]<={(PW+3){1'b0}};
	end
	else
	begin
		st2<=st1;
		lt2<=lt1;
		for(k=0;k<8;k=k+1)
			pr[k]<=a2[k];
	end
end

wire signed [PW+3:0] a3[0:3];
generate
for(g=0;g<4;g=g+1)
	assign a3[g]=pr[2*g]+pr[2*g+1];
endgenerate

wire signed [PW+4:0] a4[0:1];
generate
for(g=0;g<2;g=g+1)
	assign a4[g]=a3[2*g]+a3[2*g+1];
endgenerate

wire signed [PW+5:0] a5=a4[0]+a4[1];
reg signed [PW+5:0] sm;
reg st3,lt3;

always @(posedge clk or negedge rstn)
begin
	if(!rstn)
	begin
		st3<=0;
		lt3<=0;
		sm<={(PW+6){1'b0}};
	end
	else
	begin
		st3<=st2;
		lt3<=lt2;
		sm<=a5;
	end
end

wire signed [ACCW-1:0] tx={{SX{sm[GW-1]}},sm};
wire signed [ACCW-1:0] sum=acc_o+tx;
wire signed [ACCW-1:0] half={{(ACCW-1){1'b0}},1'b1}<<<(OSH-1);
wire signed [ACCW-1:0] rounded=sum+half;
wire signed [ACCW-1:0] shifted=rounded>>>OSH;

wire signed [15:0] sat=
	(shifted>32'sd32767)?16'sd32767:
	(shifted<-32'sd32768)?-16'sd32768:shifted[15:0];

always @(posedge clk or negedge rstn)
begin
	if(!rstn)
	begin
		acc_o<=0;
		y<=0;
		y_valid<=0;
	end
	else
	begin
		y_valid<=0;
		if(lt3)
		begin
			y<=sat;
			y_valid<=1;
			acc_o<=0;
		end
		else if(st3)
			acc_o<=tx;
		else
			acc_o<=sum;
	end
end

endmodule
