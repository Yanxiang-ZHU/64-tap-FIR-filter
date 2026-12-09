// This testbench checks every sample group returned by the window while a stream is
// pushed through it. It verifies the write-through value on the accept cycle.
`timescale 1ns / 1ps
module tb_fir_win;
    integer dump_en;
    initial begin
        dump_en = $test$plusargs("VCD");
        if (dump_en) begin
            $dumpfile("sim/tb_fir_win.vcd");
            $dumpvars(0, tb_fir_win);
        end
    end
    localparam integer P  = 8;
    localparam integer K  = 8;
    localparam integer NS = 200;
    reg  clk, rstn;
    reg  we;
    reg  signed [15:0] din;
    reg  [2:0] gidx;
    wire signed [P*16-1:0] xg;
    // GATE builds have fixed parameters, so omit the parameter override.
`ifdef GATE
    fir_win dut (
`else
    fir_win #(.P(P),
        .K(K)) dut (
`endif
        .clk(clk),
        .rstn(rstn),
        .we(we),
        .din(din),
        .gidx(gidx),
        .xg(xg)
    );
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end
    reg signed [15:0] stim [0:NS-1];
    integer errors, n, p, j, seed;
    function signed [15:0] xs;
        input integer idx;
        begin
            if (idx < 0) xs = 16'sd0;
            else         xs = stim[idx];
        end
    endfunction
    task check;
        input integer nn;
        input integer jj;
        integer pp;
        reg signed [15:0] exp;
        begin
            for (pp = 0; pp < P; pp = pp + 1) begin
                exp = xs(nn - pp - P*jj);
                if (xg[pp*16 +: 16] !== exp) begin
                    $display("FAIL n=%0d j=%0d p=%0d got %0d exp %0d",
                             nn, jj, pp, xg[pp*16 +: 16], exp);
                    errors = errors + 1;
                end
            end
        end
    endtask
    initial begin
        errors = 0; seed = 32'hbeef_0042;
        rstn = 1'b0; we = 1'b0; din = 16'sd0; gidx = 3'd0;
        for (n = 0; n < NS; n = n + 1) begin
            stim[n] = $random(seed);
            if (stim[n] == -16'sd32768) stim[n] = 16'sd32767;
        end
        repeat (3) @(posedge clk);
        @(negedge clk); rstn = 1'b1;
        @(negedge clk);
        for (n = 0; n < NS; n = n + 1) begin
            for (j = 0; j < K; j = j + 1) begin
                @(negedge clk);
                gidx = j[2:0];
                if (j == 0) begin
                    din = stim[n];
                    we  = 1'b1;
                end else begin
                    we  = 1'b0;
                end
                #1;
                check(n, j);
                @(posedge clk);
            end
        end
        $display(" window %0d entries = %0d banks x %0d", P*K, P, K);
        $display(" samples pushed %0d, groups checked %0d", NS, NS*K);
        if (errors == 0) $display(" RESULT: PASS");
        else             $display(" RESULT: FAIL (%0d)", errors);
        $finish;
    end
endmodule
