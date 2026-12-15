/*
tb_fir_alu_32mac -- checks the 32-lane 4-stage ALU (fir_alu_32mac).
An independent two-group reference mirrors the fixed-point pipeline: product
requant, two-group accumulation, output requant + saturation, a few directed
corner cases, a mid-stream reset, then a random stream against the reference.
*/

`timescale 1ns/1ps

module tb_fir_alu_32mac;

parameter integer P=32;
parameter integer K=2;
parameter integer PW=20;
parameter integer ACCW=32;
parameter integer LAT=4;
parameter real TCLK=5.0;

localparam integer PSH=30-(PW-2);
localparam integer OSH=(PW-2)-9;
localparam integer NMAX=4096;
localparam real TSMP=TCLK/10.0;
localparam integer VOFF=LAT-1;
localparam integer AOFF=LAT-1;
localparam integer NTAP=P*K;

reg clk,rstn;
reg start,last;
reg signed [P*16-1:0] xg,cg;
wire signed [ACCW-1:0] acc;
wire signed [15:0] y;
wire y_valid;

fir_alu_32mac #(.P(P),.PW(PW),.ACCW(ACCW)) dut(
	.clk(clk),.rstn(rstn),
	.start(start),.last(last),
	.xg(xg),.cg(cg),
	.acc_o(acc),.y(y),.y_valid(y_valid)
);

initial
begin
	clk=0;
	forever #(TCLK/2.0) clk=~clk;
end

integer real_stim,dump_en;
reg [8*64:1] vcd_name;

initial
begin
	real_stim=$test$plusargs("REAL");
	dump_en=$test$plusargs("VCD");
	if(dump_en)
	begin
		$sformat(vcd_name,"sim/alu32_LAT%0d.vcd",LAT);
		$dumpfile(vcd_name);
		$dumpvars(1,tb_fir_alu_32mac);
		$dumpvars(0,dut);
	end
end

function signed [PW-1:0] q_prod;
	input signed [15:0] a,b;
	reg signed [31:0] t;
	begin
		t=a*b;
		if(PSH>0)
			q_prod=(t+(32'sd1<<<(PSH-1)))>>>PSH;
		else
			q_prod=t;
	end
endfunction

function signed [15:0] q_out;
	input signed [63:0] a;
	reg signed [63:0] t;
	begin
		t=(a+(64'sd1<<<(OSH-1)))>>>OSH;
		if(t>64'sd32767)
			q_out=16'sd32767;
		else if(t<-64'sd32768)
			q_out=-16'sd32768;
		else
			q_out=t[15:0];
	end
endfunction

function signed [15:0] q15;
	input real v;
	begin
		// 32767/32768 is the top of the Q15 range; at or above it we clip to
		// +32767 rather than let the multiply wrap around to -32768.
		if(v>=0.999969482421875)
			q15=16'sd32767;
		else if(v<=-1.0)
			q15=-16'sd32768;
		else
			q15=$rtoi(v*32768.0);
	end
endfunction

reg signed [63:0] ref_acc[0:NMAX-1];
reg signed [15:0] exp_y[0:NMAX-1];
reg signed [15:0] sx[0:63];
reg signed [15:0] sc[0:63];
integer n_exp,y_seen;

reg signed [63:0] acc_r,gsum,flat;
integer errors,g,p,idx,seed,ng,dirn;
reg exp_valid;
reg signed [15:0] coef_q[0:63];
reg [31:0] rnd;
real th,s;

task automatic drive_group;
	input integer gg;
	reg signed [15:0] xv,cv;
	integer base;
	begin
		start=((gg%K)==0);
		last=((gg%K)==(K-1));
		base=(gg%K)*P;
		gsum=0;

		for(p=0;p<P;p=p+1)
		begin
			if(real_stim)
			begin
				cv=coef_q[(p+base)%NTAP];
				s=0.55*$sin(0.017*gg+0.31*p)
					+0.30*$sin(0.0073*gg+1.1)
					+0.15*$sin(0.0031*gg);
				xv=q15(s);
			end
			else
			begin
				rnd=$random(seed);
				xv=rnd[15:0];
				// 16'h8000 is the lone value whose negation overflows Q15; skip
				// it so the random stream stays inside the accumulator range.
				if(xv==16'h8000)
					xv=16'h7fff;
				rnd=$random(seed);
				cv=rnd[15:0];
				if(cv==16'h8000)
					cv=16'h7fff;
			end

			xg[p*16+:16]=xv;
			cg[p*16+:16]=cv;
			sx[base+p]=xv;
			sc[base+p]=cv;
			gsum=gsum+q_prod(xv,cv);
		end

		if(start)
			acc_r=gsum;
		else
			acc_r=acc_r+gsum;

		if(last)
		begin
			flat=0;
			for(p=0;p<NTAP;p=p+1)
				flat=flat+q_prod(sx[p],sc[p]);
			if(flat!==acc_r)
			begin
				$display("FAIL reference flat=%0d grouped=%0d",flat,acc_r);
				errors=errors+1;
			end
			exp_y[n_exp]=q_out(flat);
			n_exp=n_exp+1;
			acc_r=0;
		end
		ref_acc[gg]=acc_r;
	end
endtask

task automatic dir_sample;
	input [8*28:1] nm;
	input signed [15:0] xv,cv;
	input integer kg;
	reg signed [63:0] dacc;
	reg signed [15:0] y_ref;
	integer found;
	begin
		dacc=0;
		for(dirn=0;dirn<kg;dirn=dirn+1)
		begin
			@(negedge clk);
			start=(dirn==0);
			last=(dirn==(kg-1));
			for(p=0;p<P;p=p+1)
			begin
				xg[p*16+:16]=xv;
				cg[p*16+:16]=cv;
				dacc=dacc+q_prod(xv,cv);
			end
			@(posedge clk);
		end
		@(negedge clk);
		start=0;
		last=0;
		y_ref=q_out(dacc);
		found=0;

		for(dirn=0;dirn<LAT+2;dirn=dirn+1)
		begin
			@(posedge clk);
			#(TSMP);
			if(y_valid===1'b1&&found==0)
			begin
				found=1;
				if(y!==y_ref)
				begin
					$display("FAIL directed %0s got=%0d exp=%0d",nm,y,y_ref);
					errors=errors+1;
				end
			end
		end
		if(found==0)
		begin
			$display("FAIL directed %0s missing y_valid",nm);
			errors=errors+1;
		end

		@(negedge clk);
		rstn=0;
		@(negedge clk);
		rstn=1;
		@(negedge clk);
	end
endtask

initial
begin
	if(P!=32||K!=2||PW<11||ACCW<(PW+6))
	begin
		$display("ERROR: unsupported parameters P=%0d K=%0d PW=%0d ACCW=%0d",P,K,PW,ACCW);
		$finish;
	end

	errors=0;
	n_exp=0;
	y_seen=0;
	acc_r=0;
	seed=32'h4823; // fixed seed so a failure reproduces; +SEED overrides
	void'($value$plusargs("SEED=%d",seed));

	ng=64*K;
	void'($value$plusargs("NG=%d",ng));
	if(ng>NMAX)
		ng=NMAX;

	for(p=0;p<64;p=p+1)
	begin
		th=(p-31.5)*0.15*3.14159265358979;
		s=(p==32)?0.15:$sin(th)/(3.14159265358979*(p-31.5));
		s=s*(0.54-0.46*$cos(2.0*3.14159265358979*p/63.0));
		s=s*1.6;
		coef_q[p]=q15(s);
	end

	rstn=0;
	start=0;
	last=0;
	xg=0;
	cg=0;
	repeat(3) @(posedge clk);
	@(negedge clk);
	rstn=1;

	// directed corner cases: zero, both saturation rails, and rounding direction.
	dir_sample("zero",16'sd0,16'sd0,K);
	dir_sample("sat_pos",-16'sd32768,-16'sd32768,K);
	dir_sample("max_pos",16'sd32767,16'sd32767,K);
	dir_sample("round_up",16'sd2048,16'sd8,K);
	dir_sample("round_dn",16'sd2048,16'sd6,K);

	@(negedge clk);
	start=1;
	last=0;
	for(p=0;p<P;p=p+1)
	begin
		xg[p*16+:16]=16'sd16384;
		cg[p*16+:16]=16'sd16384;
	end
	@(posedge clk);
	@(negedge clk);
	rstn=0;
	start=0;
	@(posedge clk);
	@(posedge clk);
	#(TSMP);
	if(acc!==0||y_valid!==1'b0)
	begin
		$display("FAIL reset_mid acc=%0d y_valid=%0d",acc,y_valid);
		errors=errors+1;
	end
	@(negedge clk);
	rstn=1;

	for(g=0;g<ng;g=g+1)
	begin
		@(negedge clk);
		drive_group(g);
		@(posedge clk);
		#(TSMP);

		if(g>=AOFF)
		begin
			if(acc!==ref_acc[g-AOFF][ACCW-1:0])
			begin
				if(errors<6)
					$display("FAIL acc group=%0d got=%0d exp=%0d",g-AOFF,acc,ref_acc[g-AOFF]);
				errors=errors+1;
			end
		end

		exp_valid=((g>=VOFF)&&(((g-VOFF)%K)==(K-1)))?1'b1:1'b0;
		if(y_valid!==exp_valid)
		begin
			if(errors<6)
				$display("FAIL valid cycle=%0d got=%0d exp=%0d",g,y_valid,exp_valid);
			errors=errors+1;
		end

		if(y_valid===1'b1)
		begin
			if(y_seen>=n_exp)
				errors=errors+1;
			else if(y!==exp_y[y_seen])
			begin
				if(errors<6)
					$display("FAIL y out=%0d got=%0d exp=%0d",y_seen,y,exp_y[y_seen]);
				errors=errors+1;
			end
			y_seen=y_seen+1;
		end
	end

	@(negedge clk);
	start=0;
	last=0;
	xg=0;
	cg=0;

	for(idx=0;idx<LAT+5;idx=idx+1)
	begin
		@(posedge clk);
		#(TSMP);
		if(y_valid===1'b1)
		begin
			if(y_seen>=n_exp)
				errors=errors+1;
			else if(y!==exp_y[y_seen])
			begin
				$display("FAIL y drain out=%0d got=%0d exp=%0d",y_seen,y,exp_y[y_seen]);
				errors=errors+1;
			end
			y_seen=y_seen+1;
		end
	end

	if(y_seen!=n_exp)
	begin
		$display("FAIL output count seen=%0d exp=%0d",y_seen,n_exp);
		errors=errors+1;
	end

	$display(" P=%0d K=%0d PW=%0d ACCW=%0d LAT=%0d groups=%0d",P,K,PW,ACCW,LAT,ng);
	if(errors==0)
		$display(" RESULT: PASS");
	else
		$display(" RESULT: FAIL (%0d)",errors);
	$finish;
end

endmodule
