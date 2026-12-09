// This testbench compares the complete FIR core with the floating-point reference
// model. It checks accuracy, clock phase variation, and optional input gaps.
`timescale 1ns / 1ps
module tb_fir_core;
    integer dump_en;
    initial begin
        dump_en = $test$plusargs("VCD");
        if (dump_en) begin
            $dumpfile("sim/tb_fir_core.vcd");
            $dumpvars(0, tb_fir_core);
        end
    end
    localparam integer NTAP  = 64;
    localparam integer P     = 8;
    localparam integer K     = 8;
    localparam real    NRMSE_LIMIT = 2.0;
    parameter  integer PW    = 20;
    parameter  integer ACCW  = (PW > 26) ? 40 : 32;
    reg  clk1, clk2;
    reg  rstn;
    real phase_off = 0.31;
    initial begin
        clk1 = 1'b0;
        forever #5.0 clk1 = ~clk1;
    end
    initial begin
        clk2 = 1'b0;
        void'($value$plusargs("PHASE=%f", phase_off));
        #(phase_off);
        forever #0.625 clk2 = ~clk2;
    end
    reg  signed [15:0] din;
    reg                din_valid;
    reg  signed [15:0] cin;
    reg  [5:0]         caddr;
    reg                cload;
    reg  signed [15:0] coef_q [0:NTAP-1];
    reg  signed [15:0] stim_q [0:65535];
    integer seed;
    integer ntest;
    integer i, n;
    integer do_gaps;
    wire signed [15:0] dout;
    wire               dout_valid;
    real               gout;
    reg                gvalid;
    fir_core #(.P(P),
        .K(K),
        .PW(PW),
        .ACCW(ACCW)) u_dut (
        .rstn(rstn),
        .clk1(clk1),
        .clk2(clk2),
        .din(din),
        .din_valid(din_valid),
        .cin(cin),
        .caddr(caddr),
        .cload(cload),
        .dout(dout),
        .dout_valid(dout_valid)
    );
    fir_golden #(.N(NTAP)) u_gold (
        .rst_n(rstn),
        .clk1(clk1),
        .clk2(clk2),
        .din_valid(din_valid),
        .din(din),
        .cin(cin),
        .caddr(caddr),
        .cload(cload),
        .yout(gout),
        .yvalid(gvalid)
    );
    real    gq [0:65535];
    real    dq [0:65535];
    integer ng, nd;
    always @(posedge clk1) begin
        if (gvalid && (ng < ntest)) begin gq[ng] = gout; ng = ng + 1; end
    end
    always @(posedge clk2) begin
        if (dout_valid && (nd < ntest)) begin
            dq[nd] = $itor(dout) / 512.0;
            nd = nd + 1;
        end
    end
    function signed [15:0] urand_q15;
        reg [15:0] r;
        begin
            r = $random(seed);
            if (r == 16'h8000) r = 16'h7FFF;
            urand_q15 = r;
        end
    endfunction
    task preload_coefficients;
        begin
            @(negedge clk2);
            for (i = 0; i < NTAP; i = i + 1) begin
                cin   = coef_q[i];
                caddr = i[5:0];
                cload = 1'b1;
                @(negedge clk2);
            end
            cload = 1'b0;
        end
    endtask
    task stream_samples;
        begin
            for (i = 0; i < ntest; i = i + 1) begin
                @(negedge clk1);
                if (do_gaps && (($random(seed) & 32'h7) == 0)) begin
                    din_valid = 1'b0;
                    repeat (1 + ($random(seed) & 32'h3)) @(negedge clk1);
                end
                din       = stim_q[i];
                din_valid = 1'b1;
            end
            @(negedge clk1);
            din_valid = 1'b0;
            din       = 16'sd0;
        end
    endtask
    real    ymax, ymin, span, sumsq, err, wc;
    real    nrmse_avg, nrmse_wc;
    integer errors;
    task report_and_check;
        integer k;
        begin
            ymax = -1.0e30;  ymin = 1.0e30;
            for (k = 0; k < ntest; k = k + 1) begin
                if (gq[k] > ymax) ymax = gq[k];
                if (gq[k] < ymin) ymin = gq[k];
            end
            span = ymax - ymin;
            if (span < 1.0e-6) span = 1.0;
            sumsq = 0.0;  wc = 0.0;
            for (k = 0; k < ntest; k = k + 1) begin
                err = dq[k] - gq[k];
                sumsq = sumsq + err*err;
                if (err < 0.0) err = -err;
                if (err > wc)  wc  = err;
            end
            nrmse_avg = $sqrt(sumsq / ntest) / span * 100.0;
            nrmse_wc  = wc / span * 100.0;
            $display("   outputs dut=%0d golden=%0d", nd, ng);
            $display("   golden y range %.4f .. %.4f (span %.4f)", ymin, ymax, span);
            $display("   NRMSE  average    %.4f %%", nrmse_avg);
            $display("   NRMSE  worst case %.4f %%", nrmse_wc);
            $display("   max abs error     %.6f (%.3f LSB of Q7.9)", wc, wc*512.0);
            if (nd != ng) begin
                $display("   FAIL: output count mismatch");
                errors = errors + 1;
            end
            if (nrmse_wc > NRMSE_LIMIT) begin
                $display("   FAIL: worst-case NRMSE above %.1f %%", NRMSE_LIMIT);
                errors = errors + 1;
            end
        end
    endtask
    initial begin
        errors = 0;
        rstn = 1'b0;
        din = 0; din_valid = 0; cin = 0; caddr = 0; cload = 0;
        ng = 0; nd = 0;
        seed = 32'h4823;
        ntest = 10000;
        do_gaps = 0;
        void'($value$plusargs("SEED=%d",  seed));
        void'($value$plusargs("NTEST=%d", ntest));
        do_gaps = $test$plusargs("GAPS");
        for (i = 0; i < NTAP; i = i + 1) coef_q[i] = urand_q15();
        for (i = 0; i < ntest; i = i + 1) stim_q[i] = urand_q15();
        #50 rstn = 1'b1;
        preload_coefficients;
        stream_samples;
        wait (nd >= ntest);
        #20;
        $display(" samples %0d   seed %h   phase %.3f ns   gaps %0d",
                 ntest, seed, phase_off, do_gaps);
        report_and_check;
        if (errors == 0) $display(" RESULT: PASS");
        else             $display(" RESULT: FAIL (%0d error class(es))", errors);
        $finish;
    end
    initial begin
        #(420000);
        $display("ERROR: timeout -- nd=%0d ng=%0d", nd, ng);
        $finish;
    end
endmodule
