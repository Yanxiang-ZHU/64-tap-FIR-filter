// This testbench checks the ALU pipeline variants against an independent fixed-point
// model. It verifies accumulator values, output timing, and saturation.
`timescale 1ns / 1ps
module tb_fir_alu_pipe;
    parameter integer P    = 8;
    parameter integer K    = 8;
    parameter integer PW   = 20;
    parameter integer ACCW = 32;
    parameter integer LAT  = 2;
    parameter integer LAT_ACC = 0;
    localparam integer PSH  = 30 - (PW - 2);
    localparam integer OSH  = (PW - 2) - 9;
    localparam integer NMAX = 4096;
    reg  clk, rstn;
    reg  start, last;
    reg  signed [P*16-1:0] xg, cg;
    wire signed [ACCW-1:0] acc;
    wire signed [15:0]     y;
    wire                   y_valid;
`ifdef USE_PIPE4
  `define DUTMOD fir_alu_pipe4
`elsif USE_PIPE3
  `define DUTMOD fir_alu_pipe3
`else
  `define DUTMOD fir_alu
`endif
`ifdef GATE
    `DUTMOD dut (
`else
    `DUTMOD #(.P(P),
        .PW(PW),
        .ACCW(ACCW)) dut (
`endif
        .clk(clk),
        .rstn(rstn),
        .start(start),
        .last(last),
        .xg(xg),
        .cg(cg),
        .acc_o(acc),
        .y(y),
        .y_valid(y_valid)
    );
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end
    integer      dump_en;
    integer      real_stim;
    reg [8*64:1] vcd_name;
    initial begin
        real_stim = $test$plusargs("REAL");
        dump_en   = $test$plusargs("VCD");
        if (dump_en) begin
            $sformat(vcd_name, "sim/alu_LAT%0d.vcd", LAT);
            $dumpfile(vcd_name);
            $dumpvars(1, tb_fir_alu_pipe);
            $dumpvars(0, dut);
        end
    end
    function signed [PW-1:0] q_prod;
        input signed [15:0] a, b;
        reg   signed [31:0] t;
        begin
            t = a * b;
            if (PSH > 0) q_prod = (t + (32'sd1 <<< (PSH-1))) >>> PSH;
            else         q_prod = t;
        end
    endfunction
    reg signed [63:0] ref_acc [0:NMAX-1];
    reg signed [15:0] exp_y   [0:NMAX-1];
    integer n_exp;
    integer y_head, y_seen;
    reg signed [63:0] acc_r, gsum, ysh;
    reg signed [15:0] y_ref;
    integer errors, g, p, idx, seed, ng;
    integer lata;
    reg signed [15:0] coef_q [0:63];
    reg        [31:0] rnd;
    real              th, s;
    function signed [15:0] q15;
        input real v;
        begin
            if (v >=  0.999969482421875) q15 =  16'sd32767;
            else if (v <= -1.0)          q15 = -16'sd32768;
            else                         q15 = $rtoi(v * 32768.0);
        end
    endfunction
    task automatic drive_group;
        input integer gg;
        reg signed [15:0] xv, cv;
        begin
            start = (gg % K) == 0;
            last  = (gg % K) == (K-1);
            gsum = 0;
            for (p = 0; p < P; p = p + 1) begin
                if (real_stim) begin
                    cv = coef_q[(p + 8*(gg % K)) % 64];
                    s  = 0.55*$sin(0.017*gg + 0.31*p)
                       + 0.30*$sin(0.0073*gg + 1.1)
                       + 0.15*$sin(0.0031*gg);
                    xv = q15(s);
                end else begin
                    rnd = $random(seed);
                    xv  = rnd[15:0];
                    if (xv == 16'sh8000) xv = 16'sh7fff;
                    rnd = $random(seed);
                    cv  = rnd[15:0];
                    if (cv == 16'sh8000) cv = 16'sh7fff;
                end
                xg[p*16 +: 16] = xv;
                cg[p*16 +: 16] = cv;
                gsum = gsum + q_prod(xv, cv);
            end
            if (start) acc_r = gsum;
            else       acc_r = acc_r + gsum;
            if (last) begin
                ysh = (acc_r + (64'sd1 <<< (OSH-1))) >>> OSH;
                if      (ysh >  64'sd32767) y_ref =  16'sd32767;
                else if (ysh < -64'sd32768) y_ref = -16'sd32768;
                else                        y_ref = ysh[15:0];
                exp_y[n_exp] = y_ref;
                n_exp = n_exp + 1;
                acc_r = 0;
            end
            ref_acc[gg] = acc_r;
        end
    endtask
    initial begin
        errors = 0; n_exp = 0; y_seen = 0;
        acc_r = 0; seed = 32'h4823;
        void'($value$plusargs("SEED=%d", seed));
        ng = 64*K;
        void'($value$plusargs("NG=%d", ng));
        if (ng > NMAX) ng = NMAX;
        lata = (LAT_ACC == 0) ? (LAT - 1) : LAT_ACC;
        for (p = 0; p < 64; p = p + 1) begin
            th = (p - 31.5) * 0.15 * 3.14159265358979;
            s  = (p == 32) ? 0.15 : $sin(th)/(3.14159265358979*(p-31.5));
            s  = s * (0.54 - 0.46*$cos(2.0*3.14159265358979*p/63.0));
            s  = s * 1.6;
            coef_q[p] = q15(s);
        end
        rstn = 1'b0; start = 0; last = 0; xg = 0; cg = 0;
        repeat (3) @(posedge clk);
        @(negedge clk); rstn = 1'b1;
        for (g = 0; g < ng; g = g + 1) begin
            @(negedge clk);
            drive_group(g);
            @(posedge clk);
            #1;
            if (g >= lata) begin
                if (acc !== ref_acc[g-lata][ACCW-1:0]) begin
                    if (errors < 6)
                        $display("FAIL acc  group=%0d got %0d exp %0d",
                                 g-lata, acc, ref_acc[g-lata]);
                    errors = errors + 1;
                end
            end
            if (y_valid === 1'b1) begin
                if (y_seen >= n_exp) begin
                    $display("FAIL extra y pulse (y_seen=%0d n_exp=%0d)", y_seen, n_exp);
                    errors = errors + 1;
                end else if (y !== exp_y[y_seen]) begin
                    if (errors < 6)
                        $display("FAIL y    out=%0d got %0d exp %0d",
                                 y_seen, y, exp_y[y_seen]);
                    errors = errors + 1;
                end
                y_seen = y_seen + 1;
            end
        end
        @(negedge clk);
        start = 1'b0; last = 1'b0; xg = 0; cg = 0;
        for (idx = 0; idx < LAT + 4; idx = idx + 1) begin
            @(posedge clk); #1;
            if (y_valid === 1'b1) begin
                if (y_seen >= n_exp) begin
                    $display("FAIL extra y pulse in drain");
                    errors = errors + 1;
                end else if (y !== exp_y[y_seen]) begin
                    $display("FAIL y    out=%0d got %0d exp %0d",
                             y_seen, y, exp_y[y_seen]);
                    errors = errors + 1;
                end
                y_seen = y_seen + 1;
            end
        end
        if (y_seen != n_exp) begin
            $display("FAIL output count: %0d pulses, %0d expected", y_seen, n_exp);
            errors = errors + 1;
        end
        $display("========= fir_alu unit check  (LAT=%0d) =========", LAT);
        $display(" P=%0d K=%0d PW=%0d (Q2.%0d) ACCW=%0d  LAT=%0d LAT_ACC=%0d",
                 P, K, PW, PW-2, ACCW, LAT, lata);
        $display(" stimulus    : %0s", real_stim ? "band-limited, low-pass coefs"
                                                   : "full-scale white noise");
        $display(" groups      : %0d", ng);
        $display(" outputs     : %0d seen, %0d expected", y_seen, n_exp);
        if (errors == 0) $display(" RESULT: PASS");
        else             $display(" RESULT: FAIL (%0d)", errors);
        $finish;
    end
    initial begin
        #(NMAX*40 + 20000);
        $display("ERROR: timeout -- y_seen=%0d errors=%0d", y_seen, errors);
        $finish;
    end
endmodule
