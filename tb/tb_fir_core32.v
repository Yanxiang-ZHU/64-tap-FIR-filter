/*
 * tb_fir_core32.v -- end-to-end bench for the 32-MAC core (P=32, K=2).
 * The reference re-derives the fixed-point spec from the driven samples and
 * coefficients (never the DUT internals) and checks y bit for bit, so any
 * grouping, rounding or saturation slip fails the run.  Dumps
 * sim/core32_coef.csv + core32_stream.csv for tb/nrmse_golden.py.
 */
`timescale 1ns / 1ps

module tb_fir_core32;

	localparam integer P  = 32;
	localparam integer K  = 2;
	localparam integer NW = P * K;			// 64 taps

	reg clk1, clk2, rstn;
	reg signed [15:0] din;
	reg in_valid;
	wire in_ready;
	reg cwe;
	reg [5:0] cwaddr;
	reg signed [15:0] cwdata;
	wire signed [15:0] y;
	wire y_valid;

	// GATE: netlist bakes in P/K, so don't re-parameterize.
`ifdef GATE
	fir_core32 dut (
`else
	fir_core32 #(.P(P),.K(K)) dut (
`endif
		.clk1(clk1), .clk2(clk2), .rstn(rstn),
		.din(din), .in_valid(in_valid), .in_ready(in_ready),
		.cwe(cwe), .cwaddr(cwaddr), .cwdata(cwdata),
		.y(y), .y_valid(y_valid)
	);

	integer ph10;					// clk2 offset in 0.1 ns units
	initial begin
		clk1 = 0;
		forever #5.0 clk1 = ~clk1;		// 100 MHz
	end
	initial begin
		clk2 = 0;
		#(ph10 / 10.0);
		forever #2.5 clk2 = ~clk2;		// 200 MHz
	end

	reg signed [15:0] hx [0:NW-1];			// sample history, x[n-i]
	reg signed [15:0] coef [0:NW-1];		// preloaded coefficients
	reg signed [15:0] expq [0:20000];		// expected outputs, in order
	integer qh, qt;

	function signed [15:0] spec_y;			// the fixed-point reference
		input dummy;
		integer i;
		reg signed [63:0] p, r, s;
		begin
			s = 0;
			for (i = 0; i < NW; i = i + 1) begin
				p = hx[i] * coef[i];			// exact Q2.30
				r = (p + 64'sd2048) >>> 12;		// Q2.18, ties to +inf
				s = s + r;
			end
			s = (s + 64'sd256) >>> 9;			// Q7.9, ties to +inf
			if      (s >  32767)  spec_y = 16'sd32767;
			else if (s < -32768)  spec_y = -16'sd32768;
			else                  spec_y = s[15:0];
		end
	endfunction

	task model_push;				// one accepted sample
		input signed [15:0] xv;
		integer i;
		begin
			for (i = NW-1; i > 0; i = i - 1) hx[i] = hx[i-1];
			hx[0] = xv;
			expq[qt] = spec_y(0);
			qt = qt + 1;
		end
	endtask

	task model_reset;
		integer i;
		begin
			for (i = 0; i < NW; i = i + 1) hx[i] = 16'sd0;
			qh = 0; qt = 0;
		end
	endtask

	integer errors, outs;
	always @(posedge clk2) begin
		if (rstn === 1'b1 && y_valid === 1'b1) begin
			outs = outs + 1;
			if (qh >= qt) begin
				if (errors < 12) $display("FAIL unexpected output y=%0d", y);
				errors = errors + 1;
			end else if (y !== expq[qh]) begin
				if (errors < 12)
					$display("FAIL out#%0d got %0d exp %0d", qh, y, expq[qh]);
				errors = errors + 1;
				qh = qh + 1;
			end else
				qh = qh + 1;
		end
	end

	// 2 clk2 cycles per sample = the 100 MS/s slot; anything wider is a stall
	integer cyc2, accepts, last_acc, gap2, gapbig, maxgap, empties, bpress;
	integer warm, outs_first_cyc, outs_last_cyc, census, outs_census;
`ifndef GATE
	always @(posedge clk2) begin
		cyc2 = cyc2 + 1;
		if (census && rstn === 1'b1) begin
			if (dut.accept) begin
				accepts = accepts + 1;
				if (warm > 0) warm = warm - 1;
				else if (last_acc != 0) begin
					if (cyc2 - last_acc == 2) gap2 = gap2 + 1;
					else begin
						gapbig = gapbig + 1;
						if (cyc2 - last_acc > maxgap) maxgap = cyc2 - last_acc;
					end
				end
				last_acc = cyc2;
			end
			// a STALL is an empty accept slot while the input still has data
			// to deliver.  After the stream ends the slot is empty by
			// construction, which is not a scheduling failure.
			if (dut.ph == 1'b0 && !dut.pf_v && warm == 0 && in_valid === 1'b1)
				empties = empties + 1;
			if (y_valid === 1'b1) begin
				outs_census = outs_census + 1;
				if (outs_first_cyc == 0) outs_first_cyc = cyc2;
				outs_last_cyc = cyc2;
			end
		end
	end
	always @(posedge clk1)
		if (census && rstn === 1'b1 && in_valid && !in_ready) bpress = bpress + 1;
`endif

	task drive_sample;				// one clk1 beat
		input signed [15:0] xv;
		begin
			@(negedge clk1);
			din = xv; in_valid = 1'b1;
			model_push(xv);
			// the transfer is the first posedge that sees in_ready high;
			// in_ready is combinational from clk1-domain registers, so the
			// value read right at the edge is the pre-edge value
			@(posedge clk1);
			while (!in_ready) @(posedge clk1);
			// in_valid stays high: back-to-back calls give a continuous
			// 100 MS/s stream.  stream_end drops it at the end of a section.
		end
	endtask

	task stream_end;
		begin
			@(negedge clk1);
			in_valid = 1'b0;
		end
	endtask

	task preload;					// 64 words on clk2, stream must be idle
		integer i;
		begin
			for (i = 0; i < NW; i = i + 1) begin
				@(negedge clk2);
				cwe = 1'b1; cwaddr = i[5:0]; cwdata = coef[i];
			end
			@(negedge clk2);
			cwe = 1'b0;
		end
	endtask

	task wait_drain;				// outputs catch up with samples
		integer guard;
		begin
			stream_end;				// no more samples after this point
			guard = 0;
			while (qh < qt && guard < 2000) begin
				@(negedge clk1);
				guard = guard + 1;
			end
			if (qh < qt) begin
				$display("FAIL pipeline did not drain (%0d in flight)", qt - qh);
				errors = errors + 1;
			end
		end
	endtask

	task pulse_reset;
		begin
			@(negedge clk1);
			rstn = 1'b0; in_valid = 1'b0;
			repeat (3) @(negedge clk1);
			model_reset;
			rstn = 1'b1;
			@(negedge clk1);
		end
	endtask

	integer dump_nrmse, fx, fc, sid;
	reg signed [15:0] xlog [0:20000];
	integer xlog_n;

	task nrmse_begin;
		begin
			dump_nrmse = 1; sid = 0; xlog_n = 0;
			fc = $fopen("sim/core32_coef.csv", "w");
			$fwrite(fc, "%0d", coef[0]);
			for (sid = 1; sid < NW; sid = sid + 1) $fwrite(fc, ",%0d", coef[sid]);
			$fwrite(fc, "\n");
			$fclose(fc);
			fx = $fopen("sim/core32_stream.csv", "w");
			$fwrite(fx, "x_q15,y_q79\n");
			sid = 0;
		end
	endtask

	always @(posedge clk2) begin
		if (dump_nrmse && rstn && y_valid) begin
			$fwrite(fx, "%0d,%0d\n", xlog[sid], y);
			sid = sid + 1;
		end
	end

	integer seed, ns, i, t;
	reg signed [15:0] xv;

	initial begin
		seed = 4823; ns = 2000; ph10 = 0;
		void'($value$plusargs("SEED=%d", seed));
		void'($value$plusargs("NS=%d", ns));
		void'($value$plusargs("PHASE=%d", ph10));
		if ($test$plusargs("VCD")) begin
			$dumpfile("sim/tb_fir_core32.vcd");
			$dumpvars(0, tb_fir_core32);
		end

		errors = 0; outs = 0; qh = 0; qt = 0;
		cyc2 = 0; accepts = 0; last_acc = 0; gap2 = 0; gapbig = 0; maxgap = 0;
		empties = 0; bpress = 0; warm = 40;
		outs_first_cyc = 0; outs_last_cyc = 0;
		dump_nrmse = 0;
		din = 0; in_valid = 0; cwe = 0; cwaddr = 0; cwdata = 0;
		rstn = 1'b0; census = 0;		// no X window before the first reset
		for (i = 0; i < NW; i = i + 1) begin hx[i] = 0; coef[i] = 0; end

		repeat (4) @(negedge clk1);
		rstn = 1'b0;
		repeat (4) @(negedge clk1);
		rstn = 1'b1;
		repeat (4) @(negedge clk1);

		$display("T1 zero in, zero coefs");
		for (i = 0; i < NW; i = i + 1) coef[i] = 16'sd0;
		preload;
		for (i = 0; i < 8; i = i + 1) drive_sample(16'sd0);
		wait_drain;

		$display("T2 saturation: x=c=-1 -> +32767, and the -32768 corner");
		for (i = 0; i < NW; i = i + 1) coef[i] = -16'sd32768;	// c = -1.0
		preload;
		for (i = 0; i < 8; i = i + 1) drive_sample(-16'sd32768);	// x = -1.0
		wait_drain;
		// the mirror corner: x = -1.0, c = +0.99997 -> large negative
		for (i = 0; i < NW; i = i + 1) coef[i] = 16'sd32767;
		preload;
		for (i = 0; i < 8; i = i + 1) drive_sample(-16'sd32768);
		wait_drain;

		$display("T3 rounding ties");
		for (i = 0; i < NW; i = i + 1) coef[i] = 16'sd8;		// tiny
		preload;
		drive_sample(16'sd2048);				// product hits the tie
		drive_sample(16'sd2047);
		drive_sample(16'sd2049);
		drive_sample(-16'sd2048);
		wait_drain;

		$display("T4 reset mid-stream");
		for (i = 0; i < NW; i = i + 1) begin
			coef[i] = $random(seed) >>> 16;
			if (coef[i] == -16'sd32768) coef[i] = 16'sd32767;
		end
		preload;
		for (i = 0; i < 40; i = i + 1) begin
			xv = $random(seed) >>> 16;
			if (xv == -16'sd32768) xv = 16'sd32767;
			drive_sample(xv);
		end
		pulse_reset;					// model_reset inside
		for (i = 0; i < 40; i = i + 1) begin
			xv = $random(seed) >>> 16;
			if (xv == -16'sd32768) xv = 16'sd32767;
			drive_sample(xv);
		end
		wait_drain;

		$display("T5 coef re-preload");
		for (i = 0; i < NW; i = i + 1) coef[i] = 16'sd1024 - i[15:0];
		preload;
		for (i = 0; i < 24; i = i + 1) begin
			xv = $random(seed) >>> 16;
			if (xv == -16'sd32768) xv = 16'sd32767;
			drive_sample(xv);
		end
		wait_drain;					// nothing in flight before reload
		for (i = 0; i < NW; i = i + 1) coef[i] = -16'sd512 + i[15:0];
		preload;
		for (i = 0; i < 24; i = i + 1) begin
			xv = $random(seed) >>> 16;
			if (xv == -16'sd32768) xv = 16'sd32767;
			drive_sample(xv);
		end
		wait_drain;

		$display("T6 random stream, NS=%0d", ns);
		for (i = 0; i < NW; i = i + 1) begin
			coef[i] = $random(seed) >>> 16;
			if (coef[i] == -16'sd32768) coef[i] = 16'sd32767;
		end
		preload;
		// census covers T6 only: section transitions are not stalls
		warm = 40; last_acc = 0; gap2 = 0; gapbig = 0; maxgap = 0; empties = 0;
		outs_first_cyc = 0; outs_last_cyc = 0; outs_census = 0; census = 1;
		for (i = 0; i < ns; i = i + 1) begin
			xv = $random(seed) >>> 16;
			if (xv == -16'sd32768) xv = 16'sd32767;
			drive_sample(xv);
		end
		wait_drain;
		census = 0;

		$display("T7 golden dump, NS=%0d", ns);
		pulse_reset;					// zero history for a clean golden
		for (i = 0; i < NW; i = i + 1) coef[i] = 16'sd4096;	// flat 0.125
		preload;
		nrmse_begin;
		for (i = 0; i < ns; i = i + 1) begin
			xv = $random(seed) >>> 16;
			if (xv == -16'sd32768) xv = 16'sd32767;
			xlog[xlog_n] = xv; xlog_n = xlog_n + 1;
			drive_sample(xv);
		end
		wait_drain;
		dump_nrmse = 0;
		$fclose(fx);

		#1;
		$display("seed %0d  phase %0d (0.1 ns)  outputs %0d, in-flight %0d",
			seed, ph10, outs, qt - qh);
		$display("gaps=2 %0d  gaps>2 %0d (max %0d)  starved %0d  backpressure %0d",
			gap2, gapbig, maxgap, empties, bpress);
`ifdef GATE
		$display("census skipped (netlist hides dut.accept)");
`endif
		if (outs_first_cyc != 0 && outs_census > 1)
			$display("steady rate %.1f MS/s (%0d outputs)",
				(outs_census - 1) * 1000.0 / ((outs_last_cyc - outs_first_cyc) * 5.0), outs_census);
`ifndef GATE
		if (gapbig == 0 && empties == 0 && bpress == 0)
			$display("throughput: 100 MS/s sustained, no stalls");
		else
			$display("throughput: STALLS OBSERVED");
`endif
		if (errors == 0) $display("RESULT: PASS");
		else             $display("RESULT: FAIL (%0d)", errors);
		$finish;
	end

	initial begin
		#2_000_000;
		$display("RESULT: FAIL (timeout)");
		$finish;
	end

endmodule
