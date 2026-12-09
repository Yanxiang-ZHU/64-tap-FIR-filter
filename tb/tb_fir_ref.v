// This testbench compares the fixed-point reference model with a floating-point FIR
// model. It reports output error over a long stream of samples.
`timescale 1ns / 1ps
module tb_fir_ref;
    localparam integer NTAP  = 64;
    localparam integer NTEST = 10000;
    parameter  integer PW    = 20;
    reg clk1, clk2;
    reg rstn;
    real phase_off = 0.31;
    initial begin
        clk1 = 1'b0;
        forever #5.0  clk1 = ~clk1;
    end
    initial begin
        clk2 = 1'b0;
        void'($value$plusargs("PHASE=%f", phase_off));
        #(phase_off);
        forever #0.625 clk2 = ~clk2;
    end
    reg  signed [15:0] din;
    reg                din_valid_in;
    reg  signed [15:0] cin;
    reg  [5:0]         caddr;
    reg                cload;
    reg  signed [15:0] coef_q [0:NTAP-1];
    reg  signed [15:0] stim_q [0:NTEST-1];
    integer seed;
    integer i, n;
    wire signed [15:0] dout;
    wire               dout_valid;
    real               gout;
    reg                gvalid;
    fir_core_ref #(.N(NTAP),
        .PW(PW)) u_dut (
        .rstn(rstn),
        .clk1(clk1),
        .clk2(clk2),
        .din(din),
        .din_valid_in(din_valid_in),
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
        .din_valid(din_valid_in),
        .din(din),
        .cin(cin),
        .caddr(caddr),
        .cload(cload),
        .yout(gout),
        .yvalid(gvalid)
    );
    real    gq [0:NTEST+16];
    real    dq [0:NTEST+16];
    integer ng, nd;
    always @(posedge clk1) begin
        if (gvalid && ng < NTEST+16) begin
            gq[ng] = gout;
            ng = ng + 1;
        end
    end
    always @(posedge clk1) begin
        if (dout_valid && nd < NTEST) begin
            dq[nd] = $itor(dout) / 512.0;
            nd = nd + 1;
        end
    end
    real    ymax, ymin, span;
    real    sumsq, err, wc;
    real    nrmse_avg, nrmse_wc;
    function signed [15:0] random_q15;
        reg [15:0] r;
        begin
            r = $random(seed);
            if (r == 16'h8000) r = 16'h7FFF;
            random_q15 = r;
        end
    endfunction
    initial begin
        rstn = 1'b0; din = 0; din_valid_in = 0; cin = 0; caddr = 0; cload = 0;
        ng = 0; nd = 0; seed = 4823;
        void'($value$plusargs("SEED=%d", seed));
        for (i = 0; i < NTAP; i = i + 1) begin
            coef_q[i] = random_q15();
        end
        for (i = 0; i < NTEST; i = i + 1) begin
            stim_q[i] = random_q15();
        end
        #50 rstn = 1'b1;
        @(negedge clk2);
        for (i = 0; i < NTAP; i = i + 1) begin
            cin   = coef_q[i];
            caddr = i[5:0];
            cload = 1'b1;
            @(negedge clk2);
        end
        cload = 1'b0;
        for (i = 0; i < NTEST; i = i + 1) begin
            @(negedge clk1);
            din           = stim_q[i];
            din_valid_in  = 1'b1;
        end
        @(negedge clk1);
        din_valid_in = 1'b0;
        din          = 16'sd0;
        wait (nd >= NTEST);
        #20;
        ymax = -1.0e30;  ymin = 1.0e30;
        for (i = 0; i < NTEST; i = i + 1) begin
            if (gq[i] > ymax) ymax = gq[i];
            if (gq[i] < ymin) ymin = gq[i];
        end
        span = ymax - ymin;
        sumsq = 0.0;  wc = 0.0;
        for (i = 0; i < NTEST; i = i + 1) begin
            err = dq[i] - gq[i];
            sumsq = sumsq + err*err;
            if (err < 0.0) err = -err;
            if (err > wc)  wc  = err;
        end
        if (nd != NTEST) begin
            $display("ERROR: DUT produced %0d outputs, golden produced %0d", nd, ng);
        end
        nrmse_avg = $sqrt(sumsq / NTEST) / span * 100.0;
        nrmse_wc  = wc / span * 100.0;
        $display(" samples checked     : %0d", NTEST);
        $display(" golden y range      : %.4f .. %.4f  (span %.4f)", ymin, ymax, span);
        $display(" golden hw format    : binary32 (shortreal)");
        $display(" clk2 phase offset   : %.3f ns", phase_off);
        $display(" DUT product format  : Q2.%0d  (%0d-bit)", PW-2, PW);
        $display(" DUT output format   : Q7.9");
        $display(" ---------------------------------------------------------");
        $display(" NRMSE  average      : %.4f %%", nrmse_avg);
        $display(" NRMSE  worst case   : %.4f %%", nrmse_wc);
        $display(" max abs error       : %.6f  (%.3f LSB of Q7.9)", wc, wc*512.0);
        if ((nd == NTEST) && (nrmse_wc < 2.0)) $display(" RESULT: PASS");
        else                                  $display(" RESULT: FAIL");
        $finish;
    end
    initial begin
        #(NTEST * 10 * 4 + 100000);
        $display("ERROR: timeout -- nd=%0d ng=%0d", nd, ng);
        $finish;
    end
endmodule
