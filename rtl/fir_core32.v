/*
 * fir_core32.v
 * The finished 64-tap core: the clk1 FIFO feeds a prefetch register, then the
 * sample window and the coefficient memory feed the 32-MAC ALU. One sample
 * every two clk2 cycles, K=2 groups per sample, one group per cycle, so the
 * rate is 200 MHz / 2 = 100 MS/s and the schedule has no stall slot in it.
 * Both memories register their reads, which is why gidx and the start/last
 * tags run one cycle ahead of the data. tb_fir_core32 measures the accept gaps
 * rather than trusting the schedule.
 */

`timescale 1ns/1ps

module fir_core32 #(
	parameter integer P=32,
	parameter integer K=2,
	parameter integer PW=20,
	parameter integer ACCW=32
)(
	input  wire clk1,					// 100 MHz sample side
	input  wire clk2,					// 200 MHz core side
	input  wire rstn,
	// sample stream (clk1)
	input  wire signed [15:0] din,
	input  wire in_valid,
	output wire in_ready,
	// coefficient preload (clk2, one word per cycle)
	input  wire cwe,
	input  wire [5:0] cwaddr,
	input  wire signed [15:0] cwdata,
	// result (clk2)
	output wire signed [15:0] y,
	output wire y_valid
);

wire		f_empty, f_full;
wire [15:0]	f_rdata;
reg		pf_v;
reg [15:0]	pf_d;

// ph walks the two groups of the current sample: 0 takes the sample in (and
// reads group 0 through the window bypass), 1 reads group 1.
reg		ph;
reg		issue_d, phd;	// group issued last cycle, and which one

wire accept = (ph==1'b0) && pf_v;
wire pop    = !f_empty && (!pf_v || accept);

fir_sync #(.DW(16),.AW(3)) fifo (
	.rstn(rstn), .clk_w(clk1), .clk_r(clk2),
	.we(in_valid && !f_full), .wdata(din),
	.re(pop), .rdata(f_rdata), .empty(f_empty), .full(f_full)
);


assign in_ready = !f_full;

// the prefetch register hides FIFO empty jitter from the accept slot
always @(posedge clk2 or negedge rstn)
begin
	if(!rstn)
		pf_v <= 1'b0;
	else if(pop)
		pf_v <= 1'b1;
	else if(accept)
		pf_v <= 1'b0;
end

always @(posedge clk2 or negedge rstn)
begin
	if(!rstn)
		pf_d <= 16'sd0;
	else if(pop)
		pf_d <= f_rdata;
end

// start/last travel one cycle behind gidx so they land on the registered data
always @(posedge clk2 or negedge rstn)
begin
	if(!rstn)
	begin
		ph <= 1'b0;
		issue_d <= 1'b0;
		phd <= 1'b0;
	end
	else if(ph==1'b0)
	begin
		if(accept)
		begin
			ph <= 1'b1;
			issue_d <= 1'b1;
			phd <= 1'b0;
		end
		else				// nothing to accept: hold the slot
			issue_d <= 1'b0;
	end
	else
	begin
		ph <= 1'b0;
		issue_d <= 1'b1;
		phd <= 1'b1;
	end
end

wire start = issue_d && !phd;
wire last  = issue_d &&  phd;

wire signed [P*16-1:0] xg, cg;
wire signed [ACCW-1:0] acc_o;

fir_win_r #(.P(P),.K(K)) win (
	.clk(clk2), .rstn(rstn), .we(accept), .din(pf_d),
	.gidx({2'b0,ph}), .xg(xg)
);

fir_cmem_r #(.P(P),.K(K)) cmem (
	.clk(clk2), .we(cwe), .waddr(cwaddr), .wdata(cwdata),
	.gidx({2'b0,ph}), .cg(cg)
);

fir_alu_32mac #(.P(P),.PW(PW),.ACCW(ACCW)) alu (
	.clk(clk2), .rstn(rstn), .start(start), .last(last),
	.xg(xg), .cg(cg), .acc_o(acc_o), .y(y), .y_valid(y_valid)
);

endmodule
